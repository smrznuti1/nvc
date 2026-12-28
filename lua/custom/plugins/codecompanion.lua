vim.pack.add { 'https://github.com/olimorris/codecompanion.nvim' }

require('codecompanion').setup {
  rules = {
    opts = { chat = { enabled = false } },
  },
  adapters = {
    acp = {
      copilot_acp = function()
        return require('codecompanion.adapters').extend('copilot_acp', {
          commands = {
            default = {
              'copilot',
              '--acp',
              '--stdio',
              '--no-custom-instructions',
              '--allow-all-tools',
            },
          },
        })
      end,
    },
  },
  interactions = {
    chat = {
      adapter = 'copilot_acp',
    },
  },
  display = {
    chat = {
      window = {
        layout = 'float',
        width = 0.65,
        height = 0.8,
      },
    },
  },
}

local zindex = { behind_floaterm = 45, front = 50 }

local function restack_chat()
  local chat = require('codecompanion').last_chat()
  if not (chat and chat.ui:is_visible()) then return end

  local chat_win = chat.ui.winnr
  if vim.api.nvim_get_current_win() == chat_win then
    vim.api.nvim_win_set_config(chat_win, { zindex = zindex.front })
  elseif vim.bo.filetype == 'floaterm' then
    vim.api.nvim_win_set_config(chat_win, { zindex = zindex.behind_floaterm })
  end
end

vim.api.nvim_create_autocmd('WinEnter', {
  desc = 'Draw the focused one of chat and floaterm on top',
  callback = vim.schedule_wrap(restack_chat),
})
