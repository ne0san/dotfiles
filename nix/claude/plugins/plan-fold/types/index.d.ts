/** パネルに出している文書 */
export type FoldDoc = {
  /** どこから来たか（計画ファイルのパスなど）。チェックの記録の区切り */
  source: string
  text: string
}

declare module 'claude-code' {
  interface PluginState {
    'plan-fold': {
      doc: Shaped<FoldDoc | null>
      /** `${source}\u0000${節の id}` → 開いているか */
      open: Shaped<Record<string, boolean>>
      /** `${source}\u0000${節の id}` → 読んだ印 */
      checked: Shaped<Record<string, boolean>>
      /** plan mode の通知が示す計画ファイルのパス */
      planPath: Shaped<string>
    }
  }
}
