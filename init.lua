-----------------------------------------------------------
-- 0. Core settings
-----------------------------------------------------------
vim.g.mapleader = " "  -- Space as <leader>

-- UI
vim.opt.number = true
vim.opt.relativenumber = false
vim.opt.termguicolors = true
vim.cmd("syntax enable")

-- Indent / tabs
vim.opt.expandtab = true
vim.opt.shiftwidth = 2
vim.opt.tabstop = 2
vim.opt.smartindent = true

-- Convenience
vim.opt.mouse = "a"
--vim.opt.clipboard = "unnamedplus"
vim.opt.completeopt = { "menu", "menuone", "noselect" }

-----------------------------------------------------------
-- Diagnostics UI (force them on)
-----------------------------------------------------------
vim.diagnostic.config({
  virtual_text = true,   -- inline text (you can set to false later if noisy)
  signs = true,          -- the W / E in the gutter
  underline = true,
  update_in_insert = false,
})


-----------------------------------------------------------
-- 1. Plugin manager: lazy.nvim + plugins
-----------------------------------------------------------
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
  vim.fn.system({
    "git", "clone", "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable",
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
  ---------------------------------------------------------
  -- Colorscheme
  ---------------------------------------------------------
  {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      vim.cmd.colorscheme("tokyonight-night")
    end,
  },

  ---------------------------------------------------------
  -- LSP helpers (we use it for util.root_pattern etc.)
  ---------------------------------------------------------
  { "neovim/nvim-lspconfig" },

  ---------------------------------------------------------
  -- Completion stack
  ---------------------------------------------------------
  {
    "hrsh7th/nvim-cmp",
    dependencies = {
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
      "L3MON4D3/LuaSnip",
      "saadparwaiz1/cmp_luasnip",
      "rafamadriz/friendly-snippets",
    },
  },

  ---------------------------------------------------------
  -- Treesitter (better syntax highlighting)
  ---------------------------------------------------------
  --{
  --  "nvim-treesitter/nvim-treesitter",
  --  build = ":TSUpdate",
  --  config = function()
  --    require("nvim-treesitter.configs").setup({
  --      ensure_installed = { "go", "lua", "vim", "vimdoc", "bash", "python", "javascript" },
  --      highlight = { enable = true },
  --      indent = { enable = true },
  --    })
  --  end,
  --},
  ---------------------------------------------------------
  -- Autopairs
  ---------------------------------------------------------
  {
    "windwp/nvim-autopairs",
    config = function()
      require("nvim-autopairs").setup({})
    end,
  },
})

-----------------------------------------------------------
-- 2. Completion (nvim-cmp) setup
-----------------------------------------------------------
local cmp = require("cmp")
local luasnip = require("luasnip")

require("luasnip.loaders.from_vscode").lazy_load()

cmp.setup({
  snippet = {
    expand = function(args)
      luasnip.lsp_expand(args.body)
    end,
  },
  mapping = cmp.mapping.preset.insert({
    ["<C-Space>"] = cmp.mapping.complete(),

    -- Make Enter just insert a newline (no confirm)
    ["<CR>"] = cmp.mapping(function(fallback)
      fallback()
    end, { "i", "s" }),

    -- Use Tab to CONFIRM the current completion
    ["<Tab>"] = cmp.mapping(function(fallback)
      if cmp.visible() then
        cmp.confirm({ select = true }) -- confirm currently selected item
      elseif luasnip.expand_or_jumpable() then
        luasnip.expand_or_jump()
      else
        fallback()
      end
    end, { "i", "s" }),

    -- Shift-Tab: move to previous item / snippet jump back
    ["<S-Tab>"] = cmp.mapping(function(fallback)
      if cmp.visible() then
        cmp.select_prev_item()
      elseif luasnip.jumpable(-1) then
        luasnip.jump(-1)
      else
        fallback()
      end
    end, { "i", "s" }),
  }),  
  sources = cmp.config.sources({
    { name = "nvim_lsp" },
    { name = "luasnip" },
  }, {
    { name = "buffer" },
    { name = "path" },
  }),
  experimental = {
    ghost_text = true, -- greyed inline suggestion
  },
})

-- Connect cmp to autopairs (for function() completion)
local cmp_autopairs = require("nvim-autopairs.completion.cmp")
cmp.event:on("confirm_done", cmp_autopairs.on_confirm_done())

-----------------------------------------------------------
-- 3. LSP setup (new API, gopls)
-----------------------------------------------------------
local cmp_capabilities = require("cmp_nvim_lsp").default_capabilities()

local function lsp_on_attach(client, bufnr)
  vim.bo[bufnr].omnifunc = "v:lua.vim.lsp.omnifunc"

  local nmap = function(keys, func, desc)
    if desc then
      desc = "LSP: " .. desc
    end
    vim.keymap.set("n", keys, func, { buffer = bufnr, desc = desc })
  end

  -- Navigation / info
  nmap("gd", vim.lsp.buf.definition, "[G]oto [D]efinition")
  nmap("gD", vim.lsp.buf.declaration, "[G]oto [D]eclaration")
  nmap("gi", vim.lsp.buf.implementation, "[G]oto [I]mplementation")
  nmap("gr", vim.lsp.buf.references, "[G]oto [R]eferences")
  nmap("K", vim.lsp.buf.hover, "Hover documentation")
  nmap("<leader>d", vim.diagnostic.open_float, "[D]iagnostics for line")
  vim.keymap.set("n", "<leader>D", function()
    vim.diagnostic.setqflist()
    vim.cmd("copen")
    end, { desc = "Show all diagnostics in quickfix list" })
  

  -- Refactor / actions
  nmap("<leader>rn", vim.lsp.buf.rename, "[R]e[n]ame")
  nmap("<leader>ca", vim.lsp.buf.code_action, "[C]ode [A]ction")

  -- Format
  nmap("<leader>f", function()
    vim.lsp.buf.format({ async = true })
  end, "[F]ormat buffer")
end

-- Use lspconfig.util just for root detection helpers (not deprecated)
local util = require("lspconfig.util")

local uv = vim.uv or vim.loop  -- compatibility

vim.lsp.config("gopls", {
  on_attach = lsp_on_attach,
  capabilities = cmp_capabilities,

  -- New LSP API: root_dir(bufnr, on_dir)
  root_dir = function(bufnr, on_dir)
    -- Get the full path of the current buffer
    local fname = vim.api.nvim_buf_get_name(bufnr)

    -- If it's a brand-new unsaved buffer, just use the current working dir
    if fname == "" then
      on_dir(uv.cwd())
      return
    end

    -- Try go.work / go.mod / .git in parent dirs
    local root = util.root_pattern("go.work", "go.mod", ".git")(fname)
      or util.path.dirname(fname) -- fallback: file's directory

    on_dir(root)
  end,
})

vim.lsp.enable("gopls")



