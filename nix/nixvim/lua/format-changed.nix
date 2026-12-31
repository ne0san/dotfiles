{ ... }:

{
  # 保存時の自動フォーマットを、gitのindexから変更した行だけに限定する
  # (conform-nvimのformat_on_saveから呼ばれる)
  extraConfigLuaPre = ''
    do
      local TIMEOUT_MS = 500

      local function diff(a, b)
        local to_text = function(lines) return table.concat(lines, "\n") .. "\n" end
        return (vim.text.diff or vim.diff)(to_text(a), to_text(b), {
          result_type = "indices",
          algorithm = "histogram",
        })
      end

      -- 戻り値: indexの内容(行の配列)。比較元がなければnil、コンフリクト中はfalse
      -- gitsignsのget_hunks()は非同期更新で、編集直後の保存だと古い差分やnilを返すため、
      -- gitsignsと同じ比較元(index)を直接読む
      local function index_lines(bufnr)
        local name = vim.api.nvim_buf_get_name(bufnr)
        local path = vim.uv.fs_realpath(name)
        if not path then
          return nil
        end
        local function git(...)
          local ok, proc = pcall(vim.system, { "git", ... }, { cwd = vim.fs.dirname(path) })
          return ok and proc:wait() or { code = -1, stdout = "" }
        end
        local base = vim.fs.basename(path)
        -- --filters: 改行コード変換などを適用し、作業ツリーと同じ形で取り出す
        local blob = git("cat-file", "--filters", ":./" .. base)
        if blob.code ~= 0 then
          local unmerged = git("--literal-pathspecs", "ls-files", "-u", "--", base)
          if unmerged.code == 0 and unmerged.stdout ~= "" then
            return false
          end
          return nil
        end
        local text = blob.stdout:gsub("\r\n", "\n"):gsub("\n$", "")
        return vim.split(text, "\n", { plain = true })
      end

      -- 空白や記号の違いを無視して行同士を対応づけ、できるだけ1行単位に分けた差分を返す
      -- (そのまま比較すると、空行同士が対応して無関係な行がまとまることがある)
      local function fine_diff(lines, formatted)
        local function normalize(line)
          local word = line:gsub("[%s%p]", "")
          return word ~= "" and word or (line:gsub("%s", ""))
        end
        local hunks = {}
        local a, b = 1, 1
        local function pair_until(stop)
          while a < stop do
            if lines[a] ~= formatted[b] then
              table.insert(hunks, { a, 1, b, 1 })
            end
            a, b = a + 1, b + 1
          end
        end
        for _, h in ipairs(diff(vim.tbl_map(normalize, lines), vim.tbl_map(normalize, formatted))) do
          -- 行数0の差分は「start行目の直後」を指すため、+1して次の行に揃える
          pair_until(h[2] == 0 and h[1] + 1 or h[1])
          table.insert(hunks, h)
          a = a + h[2]
          b = b + h[4]
        end
        pair_until(#lines + 1)
        return hunks
      end

      -- 差分のうち、変更行に重なるものだけを選ぶ
      local function select_hunks(hunks, changed)
        return vim.tbl_filter(function(h)
          local first, last = h[1], h[1] + h[2] - 1
          if h[2] == 0 then
            last = first + 1 -- 挿入はfirst行目の直後に入るため、前後の行を見る
          end
          for l = first, last do
            if changed[l] then
              return true
            end
          end
          return false
        end, hunks)
      end

      -- 行番号がずれないよう、下の差分から順にreplace(start, end, 新しい行)を呼ぶ
      local function apply_hunks(hunks, formatted, replace)
        for i = #hunks, 1, -1 do
          local start, count, new_start, new_count = unpack(hunks[i])
          local first = count == 0 and start or start - 1
          replace(first, first + count, vim.list_slice(formatted, new_start, new_start + new_count - 1))
        end
      end

      _G.format_on_save_changed = function(bufnr)
        local whole = { timeout_ms = TIMEOUT_MS, lsp_format = "fallback" }
        local base = index_lines(bufnr)
        if base == nil then
          return whole -- 未追跡ファイルやgit管理外は全体をフォーマットする
        elseif base == false then
          return nil
        end

        local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
        local changed = {}
        for _, h in ipairs(diff(base, lines)) do
          for l = h[3], h[3] + h[4] - 1 do
            changed[l] = true
          end
        end
        if next(changed) == nil then
          return nil
        end

        local conform = require("conform")
        local names = vim.tbl_map(function(f) return f.name end, (conform.list_formatters_to_run(bufnr)))
        if #names == 0 then
          return nil
        end
        local function format(lines)
          return conform.format_lines(names, vim.deepcopy(lines), {
            bufnr = bufnr,
            timeout_ms = TIMEOUT_MS,
            quiet = true,
          })
        end
        local function is_blank(lines)
          return not table.concat(lines):find("%S")
        end

        local err, formatted = format(lines)
        if err or not formatted then
          vim.notify("Formatter failed. See :ConformInfo for details", vim.log.levels.WARN)
          return nil
        end
        -- フォーマッタが空を返した場合に、バッファの中身を消さない
        if is_blank(formatted) and not is_blank(lines) then
          return nil
        end

        -- 一部だけ適用すると、インデントの不揃いなどでコードが壊れることがある。
        -- 適用後をもう一度フォーマットして全体の結果と一致する(=意味が同じ)場合だけ反映する。
        -- 細かい差分でだめなら、連続した差分をまとめた単位で試す
        for _, get_diff in ipairs({ fine_diff, diff }) do
          local hunks = select_hunks(get_diff(lines, formatted), changed)
          if #hunks == 0 then
            return nil
          end
          local partial = vim.deepcopy(lines)
          apply_hunks(hunks, formatted, function(first, last, new)
            local tail = vim.list_slice(partial, last + 1)
            partial = vim.list_extend(vim.list_extend(vim.list_slice(partial, 1, first), new), tail)
          end)
          local safe = vim.deep_equal(partial, formatted)
          if not safe then
            local check_err, check = format(partial)
            safe = not check_err and vim.deep_equal(check, formatted)
          end
          if safe then
            apply_hunks(hunks, formatted, function(first, last, new)
              vim.api.nvim_buf_set_lines(bufnr, first, last, true, new)
            end)
            return nil -- 適用済みなので、conform側では何もしない
          end
        end
        vim.notify("変更行だけを安全にフォーマットできないため、スキップしました", vim.log.levels.WARN)
        return nil
      end
    end
  '';
}
