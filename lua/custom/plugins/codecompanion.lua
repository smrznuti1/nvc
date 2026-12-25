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
