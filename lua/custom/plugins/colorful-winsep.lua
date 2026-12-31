vim.pack.add { 'https://github.com/nvim-zh/colorful-winsep.nvim' }

require('colorful-winsep').setup {
  border = 'bold',
  highlight = '#ff8c42',
  animate = { enabled = false },
}
