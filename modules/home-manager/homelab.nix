# Homelab access (kubectl, talosctl, ssh, Vault)
# github.com/FinnPL/Homelab-Setup/tree/main/access
{inputs, ...}: {
  imports = [inputs.homelab.homeManagerModules.default];
}
