vim.pack.add {
  'https://github.com/olimorris/codecompanion.nvim',
  'https://github.com/HakonHarnes/img-clip.nvim',
}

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
              '--allow-all-paths',
              '--allow-all-urls',
              '--deny-tool=shell(git push:*)',
              '--deny-tool=shell(git merge:*)',
              '--deny-tool=shell(gh pr merge:*)',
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

require('img-clip').setup {
  filetypes = {
    codecompanion = {
      dir_path = vim.fn.stdpath 'cache' .. '/img-clip',
      prompt_for_file_name = false,
      template = '[Image]($FILE_PATH)',
      use_absolute_path = true,
    },
  },
}

local function paste_image_or_text()
  local types = table.concat(vim.fn.systemlist { 'wl-paste', '--list-types' }, ' ')
  if types:find('image/', 1, true) then
    require('img-clip').paste_image()
  else
    vim.api.nvim_paste(vim.fn.getreg '+', false, -1)
  end
end

vim.api.nvim_create_autocmd('FileType', {
  desc = 'Paste clipboard images into the chat as attachments',
  pattern = 'codecompanion',
  callback = function(ev)
    vim.keymap.set(
      'i',
      '<C-S-v>',
      paste_image_or_text,
      { buffer = ev.buf, desc = 'CodeCompanion: paste image or text' }
    )
  end,
})
