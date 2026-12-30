# WSL has no hardware or disks of its own: Windows supplies the kernel, and
# NixOS-WSL's module handles the rest.
{
  nixpkgs.hostPlatform = "x86_64-linux";
}
