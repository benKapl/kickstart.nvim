-- Keymaps globales. Les keymaps propres à un plugin sont déclarées dans son fichier (lua/plugins/).
-- Liste complète : `<leader>sk`, ou which-key en appuyant sur <leader>.

local map = vim.keymap.set

-- Échap efface le surlignage de recherche
map('n', '<Esc>', '<cmd>nohlsearch<CR>')

-- Déplacement par ligne affichée (gj/gk) sur les lignes wrappées. Avec un compteur (5j, 12k),
-- on garde le déplacement par ligne réelle, cohérent avec relativenumber.
for _, keys in ipairs({ { 'j', '<Down>' }, { 'k', '<Up>' } }) do
  local motion = keys[1]
  for _, lhs in ipairs(keys) do
    map({ 'n', 'x' }, lhs, "v:count == 0 ? 'g" .. motion .. "' : '" .. motion .. "'", { expr = true, silent = true })
  end
end

-- Point d'annulation après chaque ponctuation : `u` annule phrase par phrase, pas toute l'insertion
for _, c in ipairs({ ',', '.', '!', '?', ';', ':' }) do
  map('i', c, c .. '<C-g>u')
end

-- Diagnostics du buffer dans la location list
map('n', '<leader>q', vim.diagnostic.setloclist, { desc = 'Diagnostics dans la location list' })

-- Sortie du mode terminal (:terminal) ; <C-\><C-n> fonctionne aussi
map('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Quitter le mode terminal' })

-- <C-c> = Échap en insertion : sinon pas d'InsertLeave, pas d'abréviations, et l'insertion
-- en bloc (<C-q> puis I/A) n'est pas recopiée sur les autres lignes (`:help i_CTRL-C`)
map('i', '<C-c>', '<Esc>', { desc = 'Quitter le mode insertion (comme Échap)' })

-- Navigation entre fenêtres nvim (<C-h/j/k/l>) : gérée par tuios-nvim-navigator (lua/plugins/tuios.lua),
-- qui bascule sur le pane tuios adjacent au bord de l'écran.

-- Navigation vers le fichier précédent
map('n', '<leader>bb', '<cmd>e #<CR>', { desc = 'Fichier précédent (alternate)' })

-- Dossier de travail (:pwd) de l'onglet : ouvre la ligne de commande sur `:tcd `, il reste à taper le dossier
-- (<Tab> complète). Les autres onglets gardent le leur. Pour le dossier global : `:cd`.
map('n', '<leader>cd', ':tcd ', { desc = "Changer le dossier de travail de l'onglet" })

-- Onglets (tabs). Passer de l'un à l'autre : gt / gT, ou 3gt pour le 3ᵉ.
map('n', '<leader>Tn', '<cmd>tabnew<CR>', { desc = 'Nouvel onglet' })
map('n', '<leader>Ts', '<cmd>tab split<CR>', { desc = 'Buffer courant dans un nouvel onglet' })
map('n', '<leader>Tc', '<cmd>tabclose<CR>', { desc = "Fermer l'onglet" })
