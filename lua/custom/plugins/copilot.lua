vim.pack.add { 'https://github.com/folke/sidekick.nvim' }

require('sidekick').setup {}

vim.lsp.inline_completion.enable()

vim.keymap.set('n', '<Tab>', function()
  if not require('sidekick').nes_jump_or_apply() then return '<Tab>' end
end, { expr = true, desc = 'Goto/Apply next edit suggestion' })

vim.keymap.set('i', '<A-]>', function() vim.lsp.inline_completion.select { count = 1 } end, { desc = 'Next Copilot suggestion' })
vim.keymap.set('i', '<A-[>', function() vim.lsp.inline_completion.select { count = -1 } end, { desc = 'Previous Copilot suggestion' })
