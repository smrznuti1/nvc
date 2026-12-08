vim.pack.add { 'https://github.com/carlos-algms/agentic.nvim' }

local agentic = require 'agentic'
local SessionRegistry = require 'agentic.session_registry'
local AgentInstance = require 'agentic.acp.agent_instance'

local function session_cwd() return vim.fs.normalize '~/tmp' end

agentic.setup {
  provider = 'claude-agent-acp',
  acp_providers = {
    ['opencode-acp'] = {
      env = {
        NODE_EXTRA_CA_CERTS = vim.fs.normalize '~/.local/share/egzakta-ca/mkcert-egwguard-rootCA.pem',
      },
    },
  },
  acp_configs = {
    session_cwd = session_cwd,
  },
}

local function reset()
  local sessions = SessionRegistry.list()
  local current = SessionRegistry.current()
  local snapshot = vim
    .iter(sessions)
    :filter(function(s) return s.session_id ~= nil end)
    :map(function(s) return { provider = s.provider_name, id = s.session_id, current = s == current } end)
    :totable()

  for _, s in ipairs(sessions) do
    SessionRegistry.destroy(s.session_key)
  end
  AgentInstance:cleanup_all()
  vim.cmd.tcd(session_cwd())

  table.sort(snapshot, function(a, b) return not a.current and b.current end)
  for _, s in ipairs(snapshot) do
    local spec = { kind = 'load', session_id = s.id }
    if s.current then
      SessionRegistry.replace(nil, s.provider, spec)
    else
      SessionRegistry.create(s.provider, spec)
    end
  end

  vim.notify(('Agentic reset: restoring %d session(s)'):format(#snapshot))
end

require('which-key').add { { '<leader>a', group = 'AI/Agentic' } }

local function map(mode, lhs, rhs, desc) vim.keymap.set(mode, lhs, rhs, { desc = desc }) end

map('n', '<leader>ac', function() agentic.toggle { auto_add_to_context = false } end, 'Toggle chat')
map('n', '<leader>an', agentic.new_session, 'New session')
map('n', '<leader>ar', function()
  vim.cmd.tcd(session_cwd())
  agentic.restore_session()
end, 'Restore session')
map('n', '<leader>aR', reset, 'Reset and restore sessions')
map('n', '<leader>al', agentic.select_session, 'List live sessions')
map('n', '<leader>ab', agentic.add_file, 'Add current file')
map('x', '<leader>as', agentic.add_selection, 'Add selection')
map('n', '<leader>ad', agentic.add_current_line_diagnostics, 'Add line diagnostics')
map('n', '<leader>aD', agentic.add_buffer_diagnostics, 'Add buffer diagnostics')
map('n', '<leader>ax', agentic.stop_generation, 'Stop generation')

local function paste_image_or_text()
  if require('agentic.ui.clipboard_image').has_image() then
    local path = require('agentic.ui.clipboard').paste_image()
    if path then vim.paste({ path }, -1) end
  else
    vim.api.nvim_paste(vim.fn.getreg '+', false, -1)
  end
end

vim.api.nvim_create_autocmd('FileType', {
  pattern = 'AgenticInput',
  callback = function(ev)
    vim.keymap.set('i', '<C-S-v>', paste_image_or_text, { buffer = ev.buf, desc = 'Agentic: paste image or text' })
  end,
})
