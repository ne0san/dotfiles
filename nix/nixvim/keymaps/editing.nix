{ ... }:

{
  keymaps = [
    # ===== comment ======
    {
      mode = "n";
      key = "<leader>/";
      action = "<cmd>lua require('Comment.api').toggle.linewise.current()<CR>";
      options.desc = "Toggle comment";
    }
    {
      mode = "v";
      key = "<leader>/";
      action = "<esc><cmd>lua require('Comment.api').toggle.linewise(vim.fn.visualmode())<CR>";
      options.desc = "Toggle comment (visual)";
    }

    # ===== conform =====
    {
      mode = "n";
      key = "<leader>F";
      action.__raw = ''
        function()
          require('conform').format({ async = true })
        end
      '';
      options = {
        desc = "Format buffer";
        silent = true;
      };
    }
    {
      mode = "v";
      key = "<leader>f";
      action.__raw = ''
        function()
          require('conform').format({ async = true })
        end
      '';
      options.desc = "Format selection";
    }

    # ===== fold =====
    {
      mode = "n";
      key = "<leader>z";
      # markdownでは閉じるときに配下の下位セクションもまとめて閉じる
      # (開くときは1段だけ開くので、下位セクションは閉じたまま見える)
      action.__raw = ''
        function()
          local lnum = vim.fn.line(".")
          if vim.bo.filetype ~= "markdown" or vim.fn.foldlevel(lnum) == 0 or vim.fn.foldclosed(lnum) ~= -1 then
            vim.cmd("normal! za")
            return
          end
          -- カーソル位置の折りたたみ範囲を取得
          vim.cmd("normal! zc")
          local s, e = vim.fn.foldclosed(lnum), vim.fn.foldclosedend(lnum)
          vim.cmd("normal! zo")
          local base = vim.fn.foldlevel(s)
          -- 下から順に、配下の開いている折りたたみを閉じていく
          for l = e, s + 1, -1 do
            if vim.fn.foldlevel(l) > base and vim.fn.foldclosed(l) == -1 then
              vim.cmd(l .. "foldclose")
            end
          end
          vim.cmd(s .. "foldclose")
        end
      '';
      options = {
        desc = "Toggle fold";
        silent = true;
      };
    }
  ];
}
