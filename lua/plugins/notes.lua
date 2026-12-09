-- Notes zk : intégration du CLI zk (https://zk-org.github.io/zk/) : LSP (complétion des liens [[…]],
-- diagnostics de liens morts, aperçu au survol avec K) et pickers snacks pour les notes, tags, liens.
-- Le binaire `zk` doit être dans le PATH ; la config du carnet vit dans <carnet>/.zk/config.toml.
-- Hors d'un carnet, les commandes globales visent $ZK_NOTEBOOK_DIR s'il est défini, sinon le dossier courant.
-- Doc : `:help zk` — https://github.com/zk-org/zk-nvim

-- Demande un titre dans une saisie flottante (snacks input) puis appelle la commande zk `cmd`
-- avec les options + titre. Les commandes « Selection » lisent les marques '< et '>.
local function with_title(cmd, opts)
  vim.ui.input({ prompt = 'Titre : ' }, function(title)
    if not title or title == '' then
      return
    end
    require('zk.commands').get(cmd)(vim.tbl_extend('force', opts or {}, { title = title }))
  end)
end

-- Ouvre la daily d'une date (texte libre passé à `date -d` : tomorrow, "next monday" ; vide = aujourd'hui),
-- en la créant si besoin. `zk new --no-input -p` renvoie le chemin de la note existante sans la toucher,
-- sinon la crée selon le groupe de .zk/config.toml (même nom de fichier et template que `zk daily`).
-- `heading` : ligne sur laquelle placer le curseur (ex. '## TODO').
local function open_daily(when, heading)
  local root = vim.env.ZK_NOTEBOOK_DIR or require('zk.util').notebook_root(vim.fn.expand '%:p:h')
  if not root then
    vim.notify('zk : carnet introuvable ($ZK_NOTEBOOK_DIR non défini)', vim.log.levels.ERROR)
    return
  end
  local cmd = { 'zk', 'new', '--no-input', '--print-path', '--notebook-dir', root }
  if when and when ~= '' then -- sans date, zk garde l'heure réelle dans le frontmatter
    local d = vim.system({ 'date', '-d', when, '+%Y-%m-%d' }, { text = true }):wait()
    if d.code ~= 0 then
      vim.notify('Date invalide : ' .. when, vim.log.levels.ERROR)
      return
    end
    vim.list_extend(cmd, { '--date', vim.trim(d.stdout) })
  end
  table.insert(cmd, vim.fs.joinpath(root, '0-timestamps/daily'))
  local res = vim.system(cmd, { text = true }):wait()
  local path = vim.trim(res.stdout or '')
  if res.code ~= 0 or path == '' then
    vim.notify('zk new a échoué :\n' .. (res.stderr or ''), vim.log.levels.ERROR)
    return
  end
  vim.cmd.edit(vim.fn.fnameescape(path))
  if heading then
    local line = vim.fn.search('\\V\\^' .. vim.fn.escape(heading, '\\') .. '\\$', 'cw')
    if line > 0 then
      vim.cmd 'normal! zt'
    end
  end
end

-- Racine du carnet : $ZK_NOTEBOOK_DIR, sinon le carnet du buffer courant
local function notebook_root()
  local root = vim.env.ZK_NOTEBOOK_DIR or require('zk.util').notebook_root(vim.fn.expand '%:p:h')
  if not root then
    vim.notify('zk : carnet introuvable ($ZK_NOTEBOOK_DIR non défini)', vim.log.levels.ERROR)
  end
  return root
end

-- Choisit un dossier du carnet (picker snacks via vim.ui.select), relatif à la racine.
-- Exclus : config, file d'attente, PJ, timestamps (créés par <leader>zd et les groupes zk).
-- `with_meeting` : entrée MEETING en tête (meetings datés, rangés par zk sous 0-timestamps/meetings).
local excluded_dirs = { '.zk', 'old', '_attachments', '.scratch', '0-timestamps' }
local MEETING = '󰤙 meeting'
local function pick_dir(root, prompt, cb, with_meeting)
  local cmd = { 'fd', '-t', 'd', '--base-directory', root }
  for _, d in ipairs(excluded_dirs) do
    vim.list_extend(cmd, { '--exclude', d })
  end
  local res = vim.system(cmd, { text = true }):wait()
  if res.code ~= 0 then
    vim.notify('fd a échoué :\n' .. (res.stderr or ''), vim.log.levels.ERROR)
    return
  end
  local dirs = vim.tbl_map(function(d)
    return (d:gsub('/$', ''))
  end, vim.split(vim.trim(res.stdout), '\n', { trimempty = true }))
  table.sort(dirs)
  if with_meeting then
    table.insert(dirs, 1, MEETING)
  end
  vim.ui.select(dirs, { prompt = prompt }, function(dir)
    if dir then
      cb(dir)
    end
  end)
end

-- Déplace la note du buffer courant vers `dest` (absolu) par .zk/bin/mv.sh, qui réécrit
-- les liens entrants (ADR 0001), puis rouvre le buffer au nouveau chemin.
local function move_current(root, dest)
  local old = vim.api.nvim_buf_get_name(0)
  vim.cmd 'silent update'
  local res = vim.system({ 'bash', vim.fs.joinpath(root, '.zk/bin/mv.sh'), old, dest }, { text = true, env = { ZK_NOTEBOOK_DIR = root } }):wait()
  if res.code ~= 0 then
    vim.notify('zk mv a échoué :\n' .. (res.stderr or '') .. (res.stdout or ''), vim.log.levels.ERROR)
    return
  end
  local buf = vim.api.nvim_get_current_buf()
  vim.cmd.edit(vim.fn.fnameescape(vim.fs.joinpath(dest, vim.fs.basename(old))))
  vim.api.nvim_buf_delete(buf, {})
  vim.cmd 'checktime' -- recharge les buffers ouverts dont les liens ont été réécrits
  vim.notify(vim.trim(res.stdout or ''), vim.log.levels.INFO)
end

-- Change la note du buffer courant par .zk/bin/note.sh (rename, redate, to-meeting) : titre, date,
-- et chemin si besoin, liens entrants réécrits ; rouvre le buffer au chemin donné par `=> <chemin>`.
local function run_note(root, cmd, arg)
  local old = vim.api.nvim_buf_get_name(0)
  vim.cmd 'silent update'
  local args = { 'bash', vim.fs.joinpath(root, '.zk/bin/note.sh'), cmd, old }
  if arg then
    table.insert(args, arg)
  end
  local res = vim.system(args, { text = true, env = { ZK_NOTEBOOK_DIR = root } }):wait()
  if res.code ~= 0 then
    vim.notify('zk ' .. cmd .. ' a échoué :\n' .. (res.stderr or '') .. (res.stdout or ''), vim.log.levels.ERROR)
    return
  end
  local new = (res.stdout or ''):match '=> ([^\n]+)%s*$'
  local buf = vim.api.nvim_get_current_buf()
  if new and vim.fs.joinpath(root, new) ~= old then
    vim.cmd.edit(vim.fn.fnameescape(vim.fs.joinpath(root, new)))
    vim.api.nvim_buf_delete(buf, {})
  end
  vim.cmd 'checktime' -- recharge la note et les buffers dont les liens ont été réécrits
  vim.notify(vim.trim((res.stdout or ''):gsub('\n?=> [^\n]+%s*$', '')), vim.log.levels.INFO)
end

-- Valeur d'une clé du frontmatter du buffer courant (guillemets retirés), ou nil
local function frontmatter(key)
  local lines = vim.api.nvim_buf_get_lines(0, 0, 50, false)
  if lines[1] ~= '---' then
    return nil
  end
  for i = 2, #lines do
    if lines[i] == '---' then
      return nil
    end
    local v = lines[i]:match('^' .. key .. ':%s*(.-)%s*$')
    if v then
      return (v:gsub('^"(.*)"$', '%1'):gsub('\\(["\\])', '%1'))
    end
  end
end

-- Picker de notes limité à certains dossiers (hrefs) ou hors de certains (excludeHrefs)
local function notes_in(opts)
  return function()
    require('zk.commands').get 'ZkNotes'(vim.tbl_extend('force', { sort = { 'modified' } }, opts))
  end
end

-- Keymaps posées seulement sur les buffers Markdown qui appartiennent à un carnet zk
local function notebook_keymaps(buf)
  local map = function(mode, keys, func, desc)
    vim.keymap.set(mode, keys, func, { buffer = buf, desc = 'zk: ' .. desc })
  end
  -- Les notes créées depuis une sélection vont à la racine du carnet (inbox). Créer depuis
  -- un dossier de timestamps ferait appliquer par zk le groupe du dossier (nom de fichier daté
  -- imbriqué, template daily/meeting). Les daily passent par <leader>zd / <leader>zt.
  -- Déplacements (<leader>zm, <leader>zD) : toujours par .zk/bin/mv.sh (ADR 0001).
  local root = require('zk.util').notebook_root(vim.api.nvim_buf_get_name(buf))

  map('x', '<leader>zt', function()
    vim.cmd 'normal! \27' -- quitte le mode visuel pour fixer les marques '< et '>
    require('zk.commands').get 'ZkNewFromTitleSelection' { dir = root }
  end, 'Note avec la sélection pour titre')
  map('x', '<leader>zc', function()
    vim.cmd 'normal! \27' -- quitte le mode visuel pour fixer les marques '< et '>
    with_title('ZkNewFromContentSelection', { dir = root })
  end, 'Note avec la sélection pour contenu')
  map('x', '<leader>zi', ":'<,'>ZkInsertLinkAtSelection<cr>", 'Lier la sélection à une note')
  map('n', '<leader>zi', '<cmd>ZkInsertLink<cr>', 'Insérer un lien vers une note')
  map('n', '<leader>zb', '<cmd>ZkBacklinks<cr>', 'Backlinks (notes qui pointent ici)')
  map('n', '<leader>zl', '<cmd>ZkLinks<cr>', 'Liens sortants de cette note')
  map('n', '<leader>zm', function()
    pick_dir(root, 'Déplacer vers : ', function(dir)
      if dir == MEETING then
        run_note(root, 'to-meeting') -- meeting à la date du champ date, titre et tag meeting
      else
        move_current(root, vim.fs.joinpath(root, dir))
      end
    end, true)
  end, 'Déplacer la note (liens réécrits)')
  map('n', '<leader>zcr', function()
    local title = frontmatter 'title' or vim.fn.expand '%:t:r'
    local is_meeting = vim.api.nvim_buf_get_name(0):find('/0-timestamps/meetings/', 1, true)
    if is_meeting then
      title = title:gsub('^%d%d%d%d%-%d%d%-%d%d%s+', '') -- le titre d'un meeting est son sujet
    end
    vim.ui.input({ prompt = 'Nouveau titre : ', default = title }, function(new)
      if new and new ~= '' and new ~= title then
        run_note(root, 'rename', new)
      end
    end)
  end, 'Renommer (titre, fichier, liens)')
  map('n', '<leader>zcd', function()
    local current = (frontmatter 'date' or ''):sub(1, 10)
    vim.ui.input({ prompt = 'Nouvelle date (libre : yesterday, "next monday"…) : ', default = current }, function(when)
      if when and when ~= '' and when ~= current then
        run_note(root, 'redate', when)
      end
    end)
  end, 'Changer la date (timestamps replacés)')
  map('n', '<leader>zcR', function()
    local path = vim.api.nvim_buf_get_name(0)
    local dir = vim.fs.dirname(path)
    if dir == root then
      vim.notify('La note est à la racine du carnet : pas de dossier à renommer', vim.log.levels.WARN)
      return
    end
    local rel = dir:sub(#root + 2)
    vim.ui.input({ prompt = 'Nouveau chemin du dossier : ', default = rel }, function(new)
      if not new or new == '' or new == rel then
        return
      end
      vim.cmd 'silent! wall'
      local res = vim.system({ 'bash', vim.fs.joinpath(root, '.zk/bin/mv.sh'), '-n', dir, vim.fs.joinpath(root, new) },
        { text = true, env = { ZK_NOTEBOOK_DIR = root } }):wait()
      if res.code ~= 0 then
        vim.notify('zk mv -n a échoué :\n' .. (res.stderr or '') .. (res.stdout or ''), vim.log.levels.ERROR)
        return
      end
      -- Les buffers ouverts dans l'ancien dossier pointent ailleurs : rouvrir la note courante, fermer les autres
      local cur = vim.api.nvim_get_current_buf()
      vim.cmd.edit(vim.fn.fnameescape(vim.fs.joinpath(root, new, path:sub(#dir + 2))))
      for _, b in ipairs(vim.api.nvim_list_bufs()) do
        local name = vim.api.nvim_buf_get_name(b)
        if vim.api.nvim_buf_is_loaded(b) and (b == cur or name:sub(1, #dir + 1) == dir .. '/') then
          vim.api.nvim_buf_delete(b, {})
        end
      end
      vim.cmd 'checktime' -- recharge les buffers dont les liens ont été réécrits
      vim.notify(vim.trim((res.stdout or ''):gsub('zk: warning[^\n]*\n?', '')), vim.log.levels.INFO)
    end)
  end, 'Renommer le dossier de la note (liens réécrits)')
  map('n', '<leader>zD', function()
    local path = vim.api.nvim_buf_get_name(0)
    move_current(root, vim.fs.joinpath(vim.fs.dirname(path), vim.fn.fnamemodify(path, ':t:r')))
  end, 'Ranger la note dans un dossier à son nom')
end

return {
  'zk-org/zk-nvim',
  ft = 'markdown',
  cmd = { 'ZkNew', 'ZkNotes', 'ZkTags', 'ZkIndex' },
  keys = {
    {
      '<leader>zn',
      function()
        local root = notebook_root()
        if root then
          with_title('ZkNew', { dir = root })
        end
      end,
      desc = 'Nouvelle note (racine, inbox)',
    },
    {
      '<leader>zN',
      function()
        local root = notebook_root()
        if root then
          pick_dir(root, 'Dossier de la note : ', function(dir)
            local target = dir == MEETING and '0-timestamps/meetings' or dir -- zk applique le groupe meeting
            with_title('ZkNew', { dir = vim.fs.joinpath(root, target) })
          end, true)
        end
      end,
      desc = 'Nouvelle note dans un dossier (ou meeting)',
    },
    -- Ouvrir une note, par zone de la structure PARA
    { '<leader>zee', notes_in { excludeHrefs = { '0-timestamps', '4-archives' } }, desc = 'Toutes (sans timestamps ni archives)' },
    { '<leader>zea', notes_in { hrefs = { '4-archives' } }, desc = 'Archives' },
    { '<leader>zem', notes_in { hrefs = { '0-timestamps/meetings' } }, desc = 'Meetings' },
    { '<leader>zer', notes_in { hrefs = { '3-ressources' } }, desc = 'Ressources (dont personnes, organisations, médias, adresses)' },
    { '<leader>zep', notes_in { hrefs = { '1-projets' } }, desc = 'Projets' },
    { '<leader>zed', notes_in { hrefs = { '2-domaines' } }, desc = 'Domaines' },
    { '<leader>zez', notes_in { hrefs = { 'zettel' } }, desc = 'Zettel' },
    { '<leader>zeP', notes_in { hrefs = { 'prod' } }, desc = 'Prod' },
    { '<leader>zT', '<cmd>ZkTags<cr>', desc = 'Notes par tag' },
    {
      '<leader>zd',
      function()
        vim.ui.input({ prompt = 'Daily du (vide = aujourd\'hui) : ' }, function(when)
          if when then
            open_daily(when)
          end
        end)
      end,
      desc = 'Daily à une date',
    },
    {
      '<leader>zt',
      function()
        open_daily(nil, '## TODO')
      end,
      desc = 'TODO du jour (daily)',
    },
    {
      '<leader>zf',
      function()
        vim.ui.input({ prompt = 'Chercher dans les notes : ' }, function(q)
          if q and q ~= '' then
            require('zk.commands').get 'ZkNotes' { sort = { 'modified' }, match = { q } }
          end
        end)
      end,
      desc = 'Chercher dans le contenu des notes',
    },
  },
  config = function()
    require('zk').setup {
      picker = 'snacks_picker',
      lsp = {
        config = {
          cmd = { 'zk', 'lsp' },
          name = 'zk',
          capabilities = require('blink.cmp').get_lsp_capabilities(),
        },
        auto_attach = { enabled = true, filetypes = { 'markdown' } },
      },
    }

    -- Keymaps de carnet : uniquement si le fichier est dans un carnet zk (dossier parent avec .zk/)
    local function attach(buf)
      if require('zk.util').notebook_root(vim.api.nvim_buf_get_name(buf)) then
        notebook_keymaps(buf)
      end
    end
    vim.api.nvim_create_autocmd('FileType', {
      group = vim.api.nvim_create_augroup('config-zk-keymaps', { clear = true }),
      pattern = 'markdown',
      callback = function(ev)
        attach(ev.buf)
      end,
    })
    -- Le buffer qui a déclenché le chargement (ft = markdown) a déjà passé son FileType
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].filetype == 'markdown' then
        attach(buf)
      end
    end
  end,
}
