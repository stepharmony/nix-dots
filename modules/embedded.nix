# STM32 editor support (both hosts), for the Mikrocomputer course: ST's
# headers for the STM32F334 and a clangd config that points at them, so
# helix completes the LL drivers. Editor only; the cross toolchain and
# ST-Link flashing are still a draft in STM32.md.
{ flake, ... }:

{
  flake.modules.nixos.embedded =
    { pkgs, username, ... }:
    let
      st =
        repo: rev: hash:
        pkgs.fetchFromGitHub {
          owner = "STMicroelectronics";
          inherit repo rev hash;
        };

      # Pinned to the default branches' heads on 2026-12-29.
      halDriver =
        st "stm32f3xx-hal-driver" "664a3bd898dc001d253a47c3e058d4f053cc4da5"
          "sha256-QW4Vf22CmbF+nEkj4x2SDgzeGMZvnBnrPDwF1QAFPrs=";
      cmsisDevice =
        st "cmsis-device-f3" "402c039a0a6d73c31303a05e6a1d6b8b59474fa1"
          "sha256-A2qCBQfuOJwBcmayUrbtkOqh3YOjjOflUGg/ByJdcxc=";
      cmsisCore =
        st "cmsis-core" "1f0cb46299afcb71934d25ce1763915d407c2a5b"
          "sha256-Y6eZKR4bk9UJT0Tu3S32Y5Z/sFoM/gdSkig0ofzS3ls=";

      # nixpkgs' clangd wrapper always adds the host's 64-bit glibc headers,
      # which look for this file when the target is 32-bit. Empty is enough.
      glibcStub = pkgs.writeTextDir "gnu/stubs-32.h" "";
    in
    {
      # Only for the course's assignments; other C code keeps the defaults.
      # USE_FULL_LL_DRIVER exposes the init structs and LL_*_Init functions.
      hjem.users.${username}.xdg.config.files."clangd/config.yaml".text = ''
        If:
          PathMatch: .*/Mikrocomputer/Assignments/.*\.[ch]
        CompileFlags:
          Compiler: clang
          Add:
            - --target=arm-none-eabi
            - -mcpu=cortex-m4
            - -std=c11
            - -DSTM32F334x8
            - -DUSE_FULL_LL_DRIVER
            - -isystem${halDriver}/Inc
            - -isystem${cmsisDevice}/Include
            - -isystem${cmsisCore}/CMSIS/Core/Include
            - -isystem${glibcStub}
      '';
    };
}
