-- ftdetect/simple.lua
-- Filetype detection for Simple language (.spl and .cm.spl files)

vim.filetype.add({
  extension = {
    spl = "simple",
  },
  filename = {
    ["simple.sdn"] = "sdn",
  },
  pattern = {
    [".*%.cm%.spl"] = "simple",
  },
})
