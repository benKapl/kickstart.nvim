local flake = ('(builtins.getFlake "%s/.config/home-manager")'):format(vim.env.HOME)
local nom = 'bkaplan'

return {
  settings = {
    nixd = {
      nixpkgs = { expr = 'import ' .. flake .. '.inputs.nixpkgs { }' },
      options = {
        home_manager = { expr = flake .. '.homeConfigurations."' .. nom .. '".options' },
      },
    },
  },
}
