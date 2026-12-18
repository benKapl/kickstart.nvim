-- Markdown : rendu dans le buffer (titres, tableaux, listes, blocs de code, cases à cocher).
-- Le rendu s'efface sur la ligne du curseur pour éditer. Doc : `:help render-markdown`
-- https://github.com/MeanderingProgrammer/render-markdown.nvim
--
-- Diagrammes Mermaid : <leader>tM ouvre un pane tuios à côté qui dessine les blocs mermaid du fichier
-- (`tuios mermaid --watch`) et les redessine à chaque :w. `q` dans le pane le ferme.
--
-- Tâches (- [ ]) : <leader>mx bascule [x], <leader>m- bascule [-] (même état -> retour à [ ]).

-- Ouvre `tuios mermaid --watch` sur le fichier courant dans un nouveau pane tuios, sans prendre le focus
local function mermaid_pane()
  if not vim.env.TUIOS_SESSION then
    return vim.notify('Pas dans une session tuios', vim.log.levels.WARN)
  end
  local file = vim.fn.expand '%:p'
  vim.system({ 'tuios', 'new-window', 'mermaid', '--no-focus', '--', 'tuios', 'mermaid', '--watch', file }, {}, function(res)
    if res.code ~= 0 then
      vim.schedule(function()
        vim.notify('tuios mermaid : ' .. vim.trim(res.stderr or ''), vim.log.levels.ERROR)
      end)
    end
  end)
end

-- Change l'état de la case de la ligne courante ; même état -> revient à [ ]
local function set_task_state(c)
  local line = vim.api.nvim_get_current_line()
  local new = line:gsub('^(%s*[-*+] %[)(.)(%])', function(a, cur, b)
    return a .. (cur == c and ' ' or c) .. b
  end, 1)
  vim.api.nvim_set_current_line(new)
end

-- Pas de retour à la ligne visuel tant que le rendu est actif : Neovim calcule le wrap sur le texte réel,
-- donc le chemin caché des liens [[chemin|titre]] couperait la ligne trop tôt.
-- Pas via `win_options` de render-markdown : le plugin passe en état « non rendu » dès que la vue est
-- décalée à droite (leftcol > 0), il remettrait wrap, ce qui ramène la vue à gauche, rendu, nowrap… :
-- clignotement en boucle. Ici wrap suit seulement l'activation globale (<leader>tm).
-- `vim.wo[win][0]` = :setlocal, ne touche que le buffer markdown affiché dans la fenêtre.
local function sync_wrap(win)
  local buf = vim.api.nvim_win_get_buf(win)
  if vim.bo[buf].filetype == 'markdown' then
    vim.wo[win][0].wrap = not require('render-markdown').get()
  end
end

local function toggle_render()
  require('render-markdown').toggle()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    sync_wrap(win)
  end
end

-- Une teinte par niveau (palette ayu-dark) : fond = teinte mêlée au fond de l'éditeur, texte = teinte vive en gras
local heading_palette = {
  { fg = '#FF8F40', bg = '#422B20' }, -- H1 orange
  { fg = '#59C2FF', bg = '#1E374A' }, -- H2 bleu
  { fg = '#AAD94C', bg = '#2F3C23' }, -- H3 vert
  { fg = '#D2A6FF', bg = '#38314A' }, -- H4 violet
  { fg = '#E6B450', bg = '#3D3424' }, -- H5 jaune
  { fg = '#95E6CB', bg = '#2B3F3F' }, -- H6 cyan
}

local function heading_colors()
  for i, c in ipairs(heading_palette) do
    vim.api.nvim_set_hl(0, 'RenderMarkdownH' .. i .. 'Bg', { bg = c.bg, fg = c.fg, bold = true })
    vim.api.nvim_set_hl(0, 'RenderMarkdownH' .. i, { fg = c.fg, bold = true })
    vim.api.nvim_set_hl(0, '@markup.heading.' .. i .. '.markdown', { fg = c.fg, bold = true })
  end
end

return {
  'MeanderingProgrammer/render-markdown.nvim',
  init = function()
    heading_colors()
    -- redéfini à chaque `:colorscheme` pour survivre au changement de thème
    vim.api.nvim_create_autocmd('ColorScheme', { callback = heading_colors })
    -- markdown ouvert alors que le rendu est déjà actif : nowrap aussi
    vim.api.nvim_create_autocmd('BufWinEnter', {
      callback = function()
        if package.loaded['render-markdown'] then
          sync_wrap(vim.api.nvim_get_current_win())
        end
      end,
    })
    -- Pliage par section : un titre replie tout jusqu'au titre suivant de même niveau (nœuds `section` de Treesitter)
    vim.api.nvim_create_autocmd('FileType', {
      pattern = 'markdown',
      callback = function()
        vim.wo[0][0].foldmethod = 'expr'
        vim.wo[0][0].foldexpr = 'v:lua.vim.treesitter.foldexpr()'
        vim.wo[0][0].foldlevel = 99 -- tout ouvert à l'ouverture
      end,
    })
  end,
  ft = { 'markdown' },
  dependencies = { 'nvim-treesitter/nvim-treesitter', 'nvim-tree/nvim-web-devicons' },
  ---@module 'render-markdown'
  ---@type render.md.UserConfig
  opts = {
    enabled = false, -- désactivé par défaut, activer avec <leader>tm

    completions = { lsp = { enabled = true } },

    -- Hiérarchie par la largeur du fond, la bordure et la marge (pas de taille de police en terminal).
    -- Listes = une valeur par niveau, le dernier élément vaut pour les suivants. Couleurs : heading_colors().
    heading = {
      sign = false, -- rien dans la gouttière
      icons = {}, -- pas de pastille de niveau
      width = { 'full', 'full', 'block' }, -- H1-H2 : toute la ligne ; H3+ : le texte seul
      border = { true, false }, -- barres ▄ / ▀ autour du H1 seulement
      border_virtual = true,
      left_margin = 0, -- le titre (et son fond) commence pile à l'indentation de sa section
      left_pad = 0,
      right_pad = 2,
    },

    code = {
      style = 'full', -- icône + nom du langage
      width = 'block', -- fond limité à la largeur du code
      left_pad = 2,
      right_pad = 2,
      border = 'thick',
      language_name = true,
    },

    bullet = { icons = { '●', '○', '◆', '◇' } },

    checkbox = {
      unchecked = { icon = '󰄱 ' },
      checked = { icon = '󰱒 ' },
      custom = { todo = { raw = '[-]', rendered = '󰥔 ', highlight = 'RenderMarkdownTodo' } },
    },

    pipe_table = { preset = 'round' }, -- coins arrondis ('heavy' et 'double' existent aussi)

    -- indente le contenu sous chaque titre, sans barre ▎ : H1-H2 au bord, puis 2 colonnes par niveau
    indent = { enabled = true, icon = '', skip_level = 2 },

    anti_conceal = { enabled = true }, -- montre la source sur la ligne du curseur
  },
  keys = {
    { '<leader>tm', toggle_render, ft = 'markdown', desc = 'Rendu Markdown on/off' },
    { '<leader>tM', mermaid_pane, ft = 'markdown', desc = 'Diagrammes Mermaid (pane tuios)' },
    { '<leader>mx', function() set_task_state 'x' end, ft = 'markdown', desc = 'Tâche DONE [x]' },
    { '<leader>m-', function() set_task_state '-' end, ft = 'markdown', desc = 'Tâche en cours [-]' },
  },
}
