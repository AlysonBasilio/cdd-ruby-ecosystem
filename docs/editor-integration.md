# Editor diagnostics

Install the `cdd-ruby` 0.3.0 gem and make `cdd-lsp` available on the editor's PATH. Run it as a standard Language Server Protocol server over stdio. The server reads the workspace's `.cdd.yml` and analyzes open Ruby buffers together with the project files. Unsaved edits can change diagnostics in another open file when they add or remove a declaration.

The server provides complexity warnings and parser diagnostics. Use your usual Ruby language server for completion, navigation and refactoring. CDD works with one local workspace root per server. Diagnostics refresh on open, full-buffer edits, save and close. Reload an affected buffer after editing project files outside the editor. The server parses source and signatures locally.

## Neovim 0.11+

```lua
vim.lsp.config("cdd", {
  cmd = { "cdd-lsp" },
  filetypes = { "ruby" },
  root_markers = { ".cdd.yml", "Gemfile", ".git" },
})
vim.lsp.enable("cdd")
```

## Emacs Eglot

```elisp
(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '((ruby-mode ruby-ts-mode) . ("cdd-lsp"))))
```

Run `M-x eglot` in a Ruby buffer to use CDD as that buffer's Eglot server. In an editor that supports multiple attached language servers, run CDD alongside a general-purpose Ruby server.
