vim.pack.add {
  'https://github.com/zbirenbaum/copilot.lua',
  'https://github.com/folke/sidekick.nvim',
}

require('copilot').setup {
  panel = { enabled = false },
  suggestion = {
    auto_trigger = false,
    max_lines = 3,
    keymap = {
      accept_word = '<M-w>',
      accept_line = '<M-j>',
    },
  },
}

require('sidekick').setup {}

vim.api.nvim_create_autocmd('User', {
  pattern = { 'BlinkCmpMenuOpen', 'BlinkCmpMenuClose' },
  callback = function(args) vim.b.copilot_suggestion_hidden = args.match == 'BlinkCmpMenuOpen' end,
})

vim.keymap.set('n', '<Tab>', function()
  if not require('sidekick').nes_jump_or_apply() then return '<Tab>' end
end, { expr = true, desc = 'Goto/Apply next edit suggestion' })
