{
  description = "Xiaomi Pad 5 (nabu / SM8150-AC) Hardware-Verified Linux 7.4 NabuSuper Kernel & Multi-Distro NixOS Module";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    linux-nabu = {
      url = "github:Kumar-Jy/linux/nabu/7.4.y";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, linux-nabu }:
    let
      supportedSystems = [ "aarch64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs supportedSystems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (pkgs: {
        kernel = pkgs.callPackage ./nixos/kernel.nix {
          src = linux-nabu;
          enableGpuOc = true;
          enableFastCharge = true;
        };

        kernel-stock-clocks = pkgs.callPackage ./nixos/kernel.nix {
          src = linux-nabu;
          enableGpuOc = false;
          enableFastCharge = true;
        };

        nabu-tools = pkgs.stdenvNoCC.mkDerivation {
          pname = "xiaomi-nabu-super-tools";
          version = "1.0.0";
          src = ./common;
          nativeBuildInputs = [ pkgs.makeWrapper pkgs.gobject-introspection ];
          buildInputs = [ (pkgs.python3.withPackages (ps: [ ps.pygobject3 ])) pkgs.glib ];
          installPhase = ''
            mkdir -p $out/libexec/nabu-super $out/bin
            install -m 755 bin/nabu-ppsd          $out/libexec/nabu-super/nabu-ppsd
            install -m 755 bin/nabu-wifi-bt-fw    $out/libexec/nabu-super/nabu-wifi-bt-fw
            install -m 755 bin/nabu-isolator      $out/libexec/nabu-super/nabu-isolator
            install -m 755 bin/nabu-als-bridge    $out/libexec/nabu-super/nabu-als-bridge
            install -m 755 bin/nabu-charge-status $out/bin/nabu-charge-status
            install -m 755 bin/nabu-bypass        $out/bin/nabu-bypass
            install -m 755 bin/nabu-status        $out/bin/nabu-status
            patchShebangs $out/libexec/nabu-super $out/bin
            for bin in nabu-ppsd nabu-wifi-bt-fw nabu-isolator; do
              wrapProgram $out/libexec/nabu-super/$bin \
                --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.python3 pkgs.util-linux ]}
            done
            wrapProgram $out/libexec/nabu-super/nabu-als-bridge \
              --prefix GI_TYPELIB_PATH : "${pkgs.glib.out}/lib/girepository-1.0"
          '';
          meta = with pkgs.lib; {
            description = "Xiaomi Pad 5 (nabu) 33W PPS fast-charge, Wi-Fi/BT firmware extractor & SM8150 CPU isolator";
            license = licenses.mit;
            platforms = [ "aarch64-linux" ];
          };
        };

        default = self.packages.${pkgs.system}.kernel;
      });

      nixosModules.xiaomi-nabu = import ./nixos/default.nix { inherit self linux-nabu; };
      nixosModules.default = self.nixosModules.xiaomi-nabu;
    };
}
