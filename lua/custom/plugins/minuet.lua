vim.pack.add { 'https://github.com/milanglacier/minuet-ai.nvim' }

local key_file = vim.fs.normalize '~/.local/share/kvark-keys/sparkle'
local ca_file = vim.fs.normalize '~/.local/share/egzakta-ca/mkcert-egwguard-rootCA.pem'

require('minuet').setup {
  provider = 'openai_fim_compatible',
  n_completions = 1,
  request_timeout = 2,
  throttle = 500,
  debounce = 300,
  before_cursor_filter_length = 2,
  curl_extra_args = { '--cacert', ca_file },
  provider_options = {
    openai_fim_compatible = {
      name = 'Sparkle',
      api_key = function() return vim.fn.readfile(key_file)[1] end,
      end_point = 'https://sparkle.kvark.internal/v1/completions',
      model = 'Kvark-Sparkle-1.5-27B',
      optional = {
        max_tokens = 128,
        temperature = 0,
      },
      template = {
        prompt = function(before, after) return '<|fim_prefix|>' .. before .. '<|fim_suffix|>' .. after .. '<|fim_middle|>' end,
        suffix = false,
      },
    },
  },
  virtualtext = {
    auto_trigger_ft = { '*' },
    auto_trigger_ignore_ft = {
      'AgenticChat',
      'AgenticCode',
      'AgenticDiagnostics',
      'AgenticFiles',
      'AgenticInput',
      'AgenticTodos',
      'oil',
    },
    keymap = {
      accept = '<A-A>',
      accept_line = '<A-a>',
      accept_word = '<A-w>',
      accept_n_lines = '<A-z>',
      prev = '<A-[>',
      next = '<A-]>',
      dismiss = '<A-e>',
    },
  },
}
