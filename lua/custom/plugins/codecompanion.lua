vim.pack.add { 'https://github.com/olimorris/codecompanion.nvim' }

require('codecompanion').setup {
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
