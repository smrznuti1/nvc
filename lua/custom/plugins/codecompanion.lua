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

vim.api.nvim_create_autocmd('User', {
  pattern = 'CodeCompanionChatOpened',
  desc = 'Stack the chat float on the same level as floaterm',
  callback = function(event)
    vim.api.nvim_win_set_config(vim.fn.bufwinid(event.data.bufnr), { zindex = 50 })
  end,
})
