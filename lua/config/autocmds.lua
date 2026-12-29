-- Autocommandes et comportement au démarrage.

-- Surligne brièvement le texte copié
vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Surligner le texte copié',
  group = vim.api.nvim_create_augroup('config-highlight-yank', { clear = true }),
  callback = function()
    vim.hl.on_yank()
  end,
})

-- Repérer le pane actif. Réappliqué à chaque changement de thème, qui écrase les surbrillances.
-- La bordure du pane actif vient de colorful-winsep (lua/plugins/ui.lua).
vim.api.nvim_create_autocmd('ColorScheme', {
  desc = 'Surbrillances du pane actif',
  group = vim.api.nvim_create_augroup('config-active-pane', { clear = true }),
  callback = function()
    vim.api.nvim_set_hl(0, 'WinSeparator', { fg = '#1C222B' }) -- séparateurs inactifs discrets
    vim.api.nvim_set_hl(0, 'NormalNC', { bg = '#0F131A' }) -- panes inactifs un peu plus clairs (panel_bg Ayu)
    -- Ligne du fichier courant dans l'explorer (son curseur suit le pane actif)
    vim.api.nvim_set_hl(0, 'SnacksPickerListCursorLine', { bg = '#9E2B33', bold = true }) -- rouge franc
    -- vim.api.nvim_set_hl(0, 'CursorLine', { bg = '#9E2B33' }) --rouge franc
  end,
})

-- Ligne du curseur seulement dans le pane actif. Limité aux buffers de fichiers : l'explorer garde
-- la sienne, qui marque le fichier courant.
vim.api.nvim_create_autocmd({ 'WinEnter', 'BufEnter', 'WinLeave' }, {
  desc = 'cursorline seulement dans le pane actif',
  group = vim.api.nvim_create_augroup('config-active-cursorline', { clear = true }),
  callback = function(ev)
    if vim.bo.buftype == '' then
      vim.wo.cursorline = ev.event ~= 'WinLeave'
    end
  end,
})

-- Pliage des fichiers nix selon l'arbre Treesitter (attrsets, listes, let, fonctions…)
vim.api.nvim_create_autocmd('FileType', {
  desc = 'pliage Treesitter pour nix',
  group = vim.api.nvim_create_augroup('config-nix-fold', { clear = true }),
  pattern = 'nix',
  callback = function()
    vim.wo[0][0].foldmethod = 'expr'
    vim.wo[0][0].foldexpr = 'v:lua.vim.treesitter.foldexpr()'
    vim.wo[0][0].foldlevel = 99 -- tout ouvert à l'ouverture
  end,
})
