local function exit_zen_if_active()
  local ok, zen = pcall(require, 'snacks.zen')
  local closed = false
  if not (ok and zen.win and zen.win:valid()) then return end

  local zen_filetype = vim.api.nvim_get_option_value('filetype', { buf = zen.win.buf })

  if
    (zen_filetype == 'floaterm' and vim.fn.bufnr() == zen.win.buf)
    or zen_filetype == 'snacks_input'
  then
    zen.win:close()
    closed = true
  end
  return closed
end

-- Funcs
function CompletionForRun(arg_lead, _, _)
  local shellcmd_completions = vim.fn.getcompletion(arg_lead, 'shellcmd')
  local file_completions = vim.fn.getcompletion('edit ' .. arg_lead, 'cmdline')

  file_completions = vim.tbl_map(
    function(item) return item:gsub('([ ()%%#$])', '\\%1') end,
    file_completions
  )

  shellcmd_completions = vim.tbl_map(
    function(item) return item:gsub('([ ()%%#$])', '\\%1') end,
    shellcmd_completions
  )
  return vim.tbl_extend('keep', file_completions, shellcmd_completions)
end

function CustomCompletion(_, cmd_line, _)
  local words = vim.fn.split(cmd_line, [[\v%(\\@<!)\s+]])
  local last_word = words[#words]
  local file_completions = vim.fn.getcompletion(':e ' .. last_word, 'cmdline')
  local shellcmd_completions = vim.fn.getcompletion(last_word, 'shellcmd')
  local completions = vim.tbl_extend('keep', file_completions, shellcmd_completions)

  completions = vim.tbl_map(
    function(entry) return entry:gsub('[ %[%]()%%#$]', '\\%0') end,
    completions
  )

  table.remove(words, #words)
  local current_cmd = table.concat(words, ' ')

  if #completions > 1 then
    vim.fn.feedkeys(vim.api.nvim_replace_termcodes('<C-p>', true, false, true), 'i')
  end

  return vim.tbl_map(function(entry)
    if current_cmd ~= '' then return current_cmd .. ' ' .. entry end
    return entry
  end, completions)
end

local function zsh_history()
  local ok, lines = pcall(vim.fn.readfile, vim.env.HISTFILE or vim.fn.expand '~/.zsh_history')
  if not ok then return {} end
  local commands, pending = {}, nil
  for _, line in ipairs(lines) do
    local text = pending and (pending .. ' ' .. line) or line:gsub('^: %d+:%d+;', '')
    if text:sub(-1) == '\\' then
      pending = text:gsub('%s*\\+$', '')
    else
      pending = nil
      table.insert(commands, text)
    end
  end
  return vim.list.unique(vim.fn.reverse(commands))
end

local function set_input_text(win, text)
  vim.api.nvim_buf_set_lines(win.buf, 0, -1, false, { text })
  vim.api.nvim_win_set_cursor(win.win, { 1, #text })
end

local function zsh_history_keys()
  local entries, idx, prefix = zsh_history(), 0, ''
  local function step(delta)
    return function(win)
      if idx == 0 then prefix = win:text() end
      local i = idx + delta
      while entries[i] and not vim.startswith(entries[i], prefix) do
        i = i + delta
      end
      if i > #entries then return end
      idx = math.max(i, 0)
      set_input_text(win, entries[idx] or prefix)
    end
  end
  local function search(win)
    vim.ui.select(entries, {
      prompt = 'zsh history',
      snacks = {
        matcher = { sort_empty = true },
        sort = { fields = { 'score:desc', 'idx' } },
      },
    }, function(choice)
      if not (choice and win:valid()) then return end
      vim.api.nvim_set_current_win(win.win)
      set_input_text(win, choice)
      idx = 0
      vim.cmd.startinsert { bang = true }
    end)
  end
  return {
    i_up = { '<up>', step(1), mode = { 'i', 'n' } },
    i_down = { '<down>', step(-1), mode = { 'i', 'n' } },
    i_ctrl_r = { '<c-r>', search, mode = { 'i', 'n' } },
    c_c = {
      '<c-c>',
      function(win)
        set_input_text(win, '')
        idx = 0
      end,
      mode = { 'i', 'n' },
    },
  }
end

local function executeShellCommand()
  local opts = {
    prompt = 'Command::',
    completion = 'customlist,v:lua.CustomCompletion',
    icon_pos = false,
    prompt_pos = 'title',
    win = { keys = zsh_history_keys() },
  }
  vim.ui.input(opts, function(input)
    local win = require('snacks.input').input(opts, function() end) or nil
    if win ~= nil then
      win.destroy(win) -- vim.api.nvim_win_close(win, true)
    end
    if input == nil then return end
    local closed = exit_zen_if_active()
    if input ~= '' then
      local input_processed =
        vim.trim(input):gsub('\\[ \t]*\n', ' '):gsub('%s*\n%s*', '; '):gsub('%s+', ' ')
      local title = '\\ \\ \\ \\ \\ cmd:\\ '
        .. input_processed:sub(1, 100):gsub('[^%w_-]', '_'):sub(0, 50)
        .. '\\ \\ \\ \\ '

      local escaped_input = vim.fn.shellescape(input_processed)
      local script = string.format(
        'print -rl -- %s --- "" ""; print -rs -- %s; fc -AI; %s; printf "\\n\\n\\n----------------------------------\\n"; zsh -i',
        escaped_input,
        escaped_input,
        input_processed
      )
      vim.schedule(
        function()
          vim.cmd(
            string.format(
              'FloatermNew --height=0.5 --width=0.8 --wintype=float --name=cmd --position=bottom --autoclose=never --title=%s tmux new -- zsh -ic %s',
              title,
              vim.fn.shellescape(script, false)
            )
          )
        end
      )
    else
      vim.fn.execute ':FloatermNew --height=0.5 --width=0.8 --wintype=float --name=cmd --position=bottom --autoclose=never tmux'
    end
    if closed then
      local ok, zen = pcall(require, 'snacks.zen')
      if ok then vim.defer_fn(function() zen.zoom() end, 10) end
    end
  end)
end

local function change_cwd_to_terminal_path()
  local function find_git_root(path)
    local git_path = path .. '/.git'
    if vim.loop.fs_stat(git_path) then return path end
    local parent = vim.fn.fnamemodify(path, ':h')
    if parent == path then return nil end
    return find_git_root(parent)
  end
  vim.defer_fn(function()
    local path = vim.fn.getreg '+'
    local git_root = find_git_root(path)
    if git_root then
      vim.cmd('silent! tc ' .. git_root)
      print(git_root)
    else
      vim.cmd('silent! tc ' .. path)
      print(path)
    end
  end, 100)
end

function Close_buffer_force()
  local buftype = vim.bo.buftype
  if buftype == 'terminal' then
    vim.api.nvim_command 'q'
  else
    vim.api.nvim_command 'q!'
  end
end

_G.change_cwd_to_terminal_path = change_cwd_to_terminal_path

-- local builtin = require("telescope.builtin")
-- CMD
vim.api.nvim_create_user_command('Command', function(input)
  exit_zen_if_active()

  if input.args ~= '' then
    local input_args = input.args:gsub('([^\\])(&)', '%1\\%2')
    local escaped_cmd = vim.fn.shellescape(input_args, true)
    -- local title = "\\ \\ \\ \\ \\ cmd:\\ " .. input_args:gsub(" ", "\\ ") .. "\\ \\ \\ \\ "
    local title = input.args:sub(1, 30):gsub('[^%w_-]', '_')
    vim.cmd(
      string.format(
        'FloatermNew --height=0.5 --width=0.8 --wintype=float --name=cmd --position=bottom --autoclose=never --title=%s zsh -ic %s',
        title,
        escaped_cmd
      )
    )
  else
    vim.fn.execute ':FloatermNew --height=0.5 --width=0.8 --wintype=float --name=cmd --position=bottom --autoclose=never'
  end
end, { nargs = '*', complete = 'customlist,v:lua.CompletionForRun' })
-- vim.keymap.set("c", "<Esc>", "<C-f>", {})
vim.keymap.set('c', '<Esc>', function()
  local current_cmd = vim.fn.getcmdline()
  vim.api.nvim_feedkeys(
    vim.api.nvim_replace_termcodes('<C-c><C-\\><C-n>', true, false, true),
    'n',
    false
  )
  if current_cmd:sub(0, 7) ~= 'Command' then return end
  vim.ui.input({
    prompt = 'cmdline',
    completion = 'customlist,v:lua.CustomCompletion',
    icon_pos = false,
    prompt_pos = 'title',
    default = current_cmd,
  }, function(input)
    vim.fn.histadd('cmd', input)
    vim.fn.execute(input)
  end)
end, {})

vim.api.nvim_create_user_command(
  'OilRemote',
  function(args) vim.fn.execute('Oil oil-ssh://' .. args.args:gsub(':', '/', 1)) end,
  { desc = 'Open Remote File Using the notation: Host:Path', nargs = 1 }
)
vim.api.nvim_create_user_command('Notes', 'Neorg workspace notes', {})
vim.api.nvim_create_user_command('Pwd', function() vim.notify(vim.fn.getcwd()) end, {})

-- Workdir
vim.keymap.set('n', '<leader>b;', ':let @+ = expand("%:p")<cr>', { desc = 'Copy full buffer path' })
vim.keymap.set('n', '<leader>bn', ':let @+ = expand("%")<cr>', { desc = 'Copy only buffer name' })
vim.keymap.set(
  'n',
  '<leader>t;',
  ':let @+ = expand("%:p:h") .. "/"<cr>',
  { desc = 'Copy Current Buffer Path' }
)
vim.keymap.set('n', '<leader>tr', function()
  local path = vim.fn.expand '%:p:h'
  vim.fn.chdir(path)
end, { desc = 'Change Directory to file path' })
vim.keymap.set('n', '<leader>-', ':tc -<cr>:Pwd<cr>', { desc = 'Cd -' })
vim.keymap.set('n', '<C-p>', ':Pwd<cr>', { noremap = false, desc = 'Print Working Directory' })

-- vim.keymap.set("t", "<M-a>", function()
--   vim.fn.feedkeys("pwc\n")
--   vim.defer_fn(function()
--     -- vim.cmd("tcd " .. vim.fn.getreg("+"))
--     vim.api.nvim_set_current_dir(vim.trim(vim.fn.getreg("+")))
--     vim.api.nvim_set_current_dir(vim.trim(vim.fn.getreg("+")))
--     vim.cmd("stopinsert")
--   end, 100)
-- end, { noremap = true, silent = true, desc = "Change to terminal path" })

vim.api.nvim_create_autocmd({ 'TermRequest' }, {
  desc = 'Handles OSC 7 dir change requests',
  callback = function(ev)
    if string.sub(ev.data.sequence, 1, 4) == '\x1b]7;' then
      local dir = string.gsub(ev.data.sequence, '\x1b]7;file://[^/]*', '')
      if vim.fn.isdirectory(dir) == 0 then
        local now = vim.loop.now() / 1000 -- seconds
        local last = vim.b.osc7_last_notify or 0
        if now - last > 5 then -- 5 second cooldown
          vim.notify('invalid dir: ' .. dir)
          vim.b.osc7_last_notify = now
        end
        return
      end
      vim.api.nvim_buf_set_var(ev.buf, 'osc7_dir', dir)
      if vim.api.nvim_get_current_buf() == ev.buf then vim.cmd.cd(dir) end
    end
  end,
})
vim.api.nvim_create_autocmd({ 'BufEnter', 'WinEnter', 'DirChanged' }, {
  callback = function(ev)
    if vim.b.osc7_dir and vim.fn.isdirectory(vim.b.osc7_dir) == 1 then
      vim.cmd.cd(vim.b.osc7_dir)
    end
  end,
})

-- vim.api.nvim_set_keymap(
--   "t",
--   "<M-a>",
--   -- 'pwc<CR><C-\\><C-n><cmd>lua vim.cmd("cd " .. vim.fn.getreg("+"))<CR>',
--   { noremap = true, silent = true, desc = "Change to terminal path" }
-- )

vim.keymap.set('n', '<leader>,', function()
  local output = string.gsub(vim.fn.expand '%', '.md', '.pdf')
  local command = ':!pandoc -t pdf --pdf-engine tectonic -o '
    .. output
    .. ' --section-divs=true % ; okular '
    .. output
  vim.fn.execute(command)
end)

-- Files
vim.keymap.set('n', '<leader>L', ':!ls<cr>', { desc = 'List Items' })
-- vim.keymap.set("n", "<leader>sF", function()
--   builtin.find_files({ hidden = true })
-- end, { desc = "[S]earch [F]iles (Hidden included)" })

-- LSP
vim.keymap.set(
  'n',
  'gv',
  ':vs | lua vim.lsp.buf.definition()<cr>',
  { desc = 'Goto Definition split vertical' }
)
vim.keymap.set(
  'n',
  'gs',
  ':sp | lua vim.lsp.buf.definition()<cr>',
  { desc = 'Goto Definition split horizontal' }
)
vim.keymap.set('n', '<leader>la', vim.lsp.buf.code_action, { desc = 'Code action' })
vim.keymap.set(
  'n',
  '<leader>ld',
  vim.diagnostic.open_float,
  { desc = 'Float Diagnostic', noremap = true }
)
vim.keymap.set({ 'n' }, '<leader>lR', '<cmd>lsp restart<cr>', { silent = true, noremap = true })
vim.keymap.set({ 'n', 'v' }, '<leader>lr', function()
  -- local new_name = vim.fn.input({ prompt = "New name: " })
  -- vim.lsp.buf.rename(new_name)
  vim.lsp.buf.rename()
end, { silent = true, desc = 'Rename across project' })

-- Fonts
vim.keymap.set('n', '<C-->', ':DecreaseFont<CR>', { noremap = true, silent = true })
vim.keymap.set('n', '<C-=>', ':IncreaseFont<CR>', { noremap = true, silent = true })
vim.keymap.set('n', '<C-+>', ':IncreaseFont<CR>', { noremap = true, silent = true })
vim.keymap.set('n', '<C-0>', ':ResetFontSize<CR>', { noremap = true, silent = true })

-- Splits
vim.keymap.set('n', '|', '<cmd>vsplit<cr>', { desc = 'Vertical Split' })
vim.keymap.set('n', '\\', '<cmd>split<cr>', { desc = 'Horizontal Split' })
vim.keymap.set('n', '<leader>H', '<cmd>nohl<cr>', { desc = 'Horizontal Split' })

-- Buffer
vim.keymap.set('n', '<leader>bb', '<cmd>BufferLinePick<CR>', { desc = 'Pick buffer' })
-- vim.keymap.set('n', '<C-s>', '<cmd>w!<cr>', { desc = 'Force write' })
-- vim.api.nvim_set_keymap('n', '<leader>q', ':lua Close_buffer_force()<CR>', { noremap = true, silent = true, desc = 'Close buffer' })
vim.keymap.set(
  { 'n', 't', 'v', 'i' },
  '<C-q>',
  Close_buffer_force,
  { noremap = true, silent = true, desc = 'Close buffer' }
)
vim.keymap.set('n', '[b', '<cmd>BufferLineCyclePrev<CR>', { desc = 'Buffer Previous' })
vim.keymap.set('n', ']b', '<cmd>BufferLineCycleNext<CR>', { desc = 'Buffer Next' })
vim.keymap.set('n', '<leader>Q', ':bd!<cr>', { desc = 'Delete buffer' })
vim.keymap.set({ 'n', 'i', 't', 'v' }, '<M-w>', function()
  local filetype = vim.bo.filetype
  if filetype == 'NeogitPopup' then
    vim.fn.feedkeys('q', 'L')
    return
  end
  exit_zen_if_active()
  local win_id = vim.api.nvim_get_current_win()
  vim.fn.execute 'bd!'
  if win_id == vim.api.nvim_get_current_win() then pcall(vim.api.nvim_win_close, 0, true) end
  if filetype == 'floaterm' then vim.fn.execute 'FloatermPrev' end
end, { noremap = true })
vim.keymap.set('n', '<leader>D', ':!rm -rf %<cr>', { noremap = true, desc = 'Delete Item' })
vim.keymap.set('n', '<leader>bp', '<cmd>e #<cr>', { noremap = true, desc = 'Open previous buffer' })

-- Tabs
vim.keymap.set('n', '<leader>te', function()
  local ok, _ = pcall(vim.fn.execute, 'tab sb')
  if not ok then vim.fn.execute 'tabe' end
end, { desc = 'Open in New Tab' })
vim.keymap.set('n', '<leader>tq', ':tabclose<cr>', { desc = 'Close the Tab' })
vim.keymap.set('n', ']t', '<cmd>tabnext<cr>', { desc = 'Tab Next' })
vim.keymap.set('n', '[t', '<cmd>tabprevious<cr>', { desc = 'Tab Previous' })
vim.keymap.set({ 'n', 't', 'i' }, '<M-=>', '<cmd>tabnext<cr>', { noremap = true, silent = true })
vim.keymap.set(
  { 'n', 't', 'i' },
  '<M-->',
  '<cmd>tabprevious<cr>',
  { noremap = true, silent = true }
)
vim.keymap.set({ 'n', 't', 'i' }, '<M-b>', function()
  exit_zen_if_active()
  local codecompanion = require 'codecompanion'
  local chat = codecompanion.last_chat()
  local floaterm_focused = vim.bo.filetype == 'floaterm'
  if floaterm_focused and chat and chat.ui:is_visible() then
    vim.api.nvim_set_current_win(chat.ui.winnr)
  else
    codecompanion.toggle()
  end
end, { noremap = true, silent = true })

-- Terminal & Navigation
vim.keymap.set('n', '<leader>T', ':term tmux<cr>', { desc = 'Terminal Here' })
vim.keymap.set('t', '<C-h>', '<cmd>wincmd h<cr>', { desc = 'Terminal left window navigation' })
vim.keymap.set('t', '<C-j>', '<cmd>wincmd j<cr>', { desc = 'Terminal down window navigation' })
vim.keymap.set('t', '<C-k>', '<cmd>wincmd k<cr>', { desc = 'Terminal up window navigation' })
vim.keymap.set('t', '<C-l>', '<cmd>wincmd l<cr>', { desc = 'Terminal right window navigation' })

vim.keymap.set({ 'n', 'i', 't' }, '<C-x>', function()
  vim.api.nvim_feedkeys(
    vim.api.nvim_replace_termcodes('<C-\\><C-n>i', true, false, true),
    'i',
    false
  )
  executeShellCommand()
end, { noremap = true })
-- vim.keymap.set({ "n", "i", "t", "c" }, "<C-x>", "<C-\\><C-n>:Command ", { noremap = true })
vim.keymap.set(
  'n',
  '<leader>e',
  '<cmd>Oil<cr>',
  { silent = true, noremap = true, desc = 'Open Oil' }
)
vim.keymap.set('n', '<leader>E', function()
  local cur_buf = vim.fn.bufnr '%'
  vim.cmd 'Oil'
  local oil_buf = vim.fn.bufnr '%'
  if (oil_buf ~= cur_buf) and (vim.fn.bufexists(cur_buf) == 1) then vim.cmd('bd! ' .. cur_buf) end
end, { noremap = true, desc = 'Open Oil but close last buffer' })

-- Highlight
vim.cmd 'autocmd CursorMoved * set nohlsearch'
vim.api.nvim_set_keymap('n', 'n', 'n:set hlsearch<CR>', { noremap = true, silent = true })
vim.api.nvim_set_keymap('n', '<S-n>', '<S-n>:set hlsearch<CR>', { noremap = true, silent = true })
vim.api.nvim_set_keymap('n', '#', '#:set hlsearch<CR>', { noremap = true, silent = true })

-- Git
local function neogit_open(popup)
  local cwd = vim.fn.getcwd()
  require('neogit.lib.git.repository').instance(cwd)
  require('neogit').open { popup, cwd = cwd }
end
vim.keymap.set({ 'n', 'i', 't' }, '<M-g>', ':!git ', { noremap = true })
vim.keymap.set('n', '<leader>gb', function() neogit_open 'branch' end, { desc = 'Git branch' })
vim.keymap.set('n', '<leader>gm', function() neogit_open 'merge' end, { desc = 'Git merge' })
vim.keymap.set('n', '<leader>gB', function() neogit_open 'branch' end, { desc = 'Git branch all' })
vim.keymap.set('n', '<leader>gp', function() neogit_open 'pull' end, { desc = 'Git pull' })
vim.keymap.set('n', '<leader>gP', function() neogit_open 'push' end, { desc = 'Git push' })
vim.keymap.set(
  'n',
  '<leader>gF',
  '<cmd>!git push --force-with-lease<cr>',
  { desc = 'Git push force' }
)
vim.keymap.set('n', '<leader>gf', function() neogit_open 'fetch' end, { desc = 'Git fetch' })
vim.keymap.set('n', '<leader>gA', '<cmd>!git add -A<cr>', { desc = 'Git stage all' })
vim.keymap.set('n', '<leader>ga', '<cmd>!git add %<cr>', { desc = 'Git stage current' })
vim.keymap.set(
  'n',
  '<leader>gs',
  function() require('neogit').open { cwd = vim.fn.getcwd() } end,
  { desc = 'Git status' }
)
vim.keymap.set(
  'n',
  '<leader>gg',
  function() require('neogit').open { cwd = vim.fn.getcwd() } end,
  { desc = 'Show Neogit UI' }
)
vim.keymap.set('n', '<leader>gd', function() neogit_open 'diff' end, { desc = 'Git diff' })
vim.keymap.set('n', '<leader>gk', function() neogit_open 'branch' end, { desc = 'Git checkout' })
vim.keymap.set('n', '<leader>gc', function() neogit_open 'commit' end, { desc = 'Git commit' })
vim.keymap.set('n', '<leader>gl', function() neogit_open 'log' end, { desc = 'Git log' })

-- Other
vim.keymap.set('n', '<C-CR>', 'i<cr><Esc>', { desc = 'New Line on Cursor' })
vim.keymap.set('n', '<CR>', 'o<Esc>', { desc = 'New Line' })
vim.keymap.set('n', '<S-CR>', 'O<Esc>', { desc = 'New Line Before' })
-- vim.keymap.set({ "n", "v", "i" }, "<M-s>", ":Telescope file_browser<CR>")
-- vim.keymap.set({ "n", "v", "i" }, "<M-s>", function()
--   local buffername = vim.fn.bufname()
--   if string.match(buffername, "/$") then
--     local current_dir = require("oil").get_current_dir()
--     vim.fn.execute("Telescope file_browser path=" .. string.gsub(current_dir, " ", "\\ "), "silent")
--   else
--     vim.fn.execute("Telescope file_browser", "silent")
--   end
-- end)
vim.keymap.set({ 'n', 'v', 't', 'i' }, '<C-z>', function() end, { desc = 'Catch Ctrl Z in neovim' })

vim.keymap.set('x', 'z/', '<C-\\><C-n>`</\\%V', { desc = 'Search forward within visual selection' })
vim.keymap.set(
  'x',
  'z?',
  '<C-\\><C-n>`>?\\%V',
  { desc = 'Search backward within visual selection' }
)

vim.api.nvim_create_user_command('EmptyReg', function(register)
  if register.args == '' then error 'Please specify registry' end
  for _, reg in ipairs(register.fargs) do
    vim.fn.setreg(reg, '')
    vim.notify('Cleared - ' .. reg .. ': ' .. vim.fn.getreg(reg))
  end
end, { nargs = '*', desc = 'Clear Specified Register' })

vim.filetype.add {
  extension = {
    rules = 'yaml',
  },
}

local function ResizeWindowForFocus()
  if vim.fn.win_gettype() ~= '' or vim.bo.buftype ~= '' then return end
  local cur = vim.fn.winnr()
  local function target(a, b, total)
    local has_neighbour = vim.fn.winnr(a) ~= cur or vim.fn.winnr(b) ~= cur
    return has_neighbour and math.floor(total * 0.7) or -1
  end
  local width, height = target('h', 'l', vim.o.columns), target('j', 'k', vim.o.lines)
  if width == -1 and height == -1 then return end
  vim.api.nvim_win_resize(0, width, height)
end

vim.keymap.set(
  'n',
  '<C-w>M',
  ResizeWindowForFocus,
  { desc = 'Resize to 70% of the width and height' }
)

vim.api.nvim_create_autocmd({ 'WinEnter', 'BufWinEnter' }, {
  group = vim.api.nvim_create_augroup('ResizeWindowForFocus', { clear = true }),
  callback = ResizeWindowForFocus,
})
