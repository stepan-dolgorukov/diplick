{
  description = "Среда сборки ВКР: XeLaTeX + latexmk + Times New Roman";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];

      pkgsFor = system: import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = pkg:
          builtins.elem (nixpkgs.lib.getName pkg) [ "corefonts" ];
      };

      mkEnv = pkgs: rec {
        tex = pkgs.texliveSmall.withPackages (ps: with ps; [
          xetex
          latexmk
          collection-langcyrillic
          collection-fontsrecommended
          fontspec
          polyglossia
          unicode-math
          extsizes
          caption
          titlesec
          ulem
          booktabs
          setspace
          tex-gyre-math
        ]);

        # Свой fonts.conf вместо makeFontsConf: только каталоги окружения,
        # без системных /usr/share/fonts и /etc/fonts. Иначе fontconfig мог
        # подставить шрифт хоста (другой Times New Roman изменил бы метрики
        # титула и бланков на машине, где он установлен).
        fontsConf = pkgs.writeText "fonts.conf" ''
          <?xml version="1.0"?>
          <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
          <fontconfig>
            <dir>${pkgs.corefonts}</dir>
            <dir>${pkgs.liberation_ttf}</dir>
            <dir>${tex.texmfdist}/fonts/opentype</dir>
            <dir>${tex.texmfdist}/fonts/truetype</dir>
            <cachedir prefix="xdg">fontconfig</cachedir>
          </fontconfig>
        '';
      };
    in
    {
      devShells = nixpkgs.lib.genAttrs systems (system:
        let
          pkgs = pkgsFor system;
          inherit (mkEnv pkgs) tex fontsConf;
        in
        {
          default = pkgs.mkShell {
            name = "vkr";

            packages = [
              tex
              pkgs.poppler-utils
              pkgs.qpdf
              # fc-match/fc-list для проверок шрифтов (§ 2.4 AGENTS.md)
              pkgs.fontconfig
            ];

            FONTCONFIG_FILE = "${fontsConf}";

            shellHook = ''
              unset LD_LIBRARY_PATH
              export VKR_ENV=1
              echo "ВКР: $(xelatex --version | head -1 | sed 's/^XeTeX [^ ]* //'), latexmk $(latexmk -v | sed -n 's/.*Version \([0-9.]*\).*/\1/p')"
              echo "Сборка: ./compile.sh thesis/thesis.tex"
            '';
          };
        });

      # Сборка обоих PDF в песочнице: nix flake check
      checks = nixpkgs.lib.genAttrs systems (system:
        let
          pkgs = pkgsFor system;
          inherit (mkEnv pkgs) tex fontsConf;
        in
        {
          pdfs = pkgs.runCommand "vkr-pdfs" {
            nativeBuildInputs = [ tex pkgs.poppler-utils ];
            FONTCONFIG_FILE = "${fontsConf}";
            SOURCE_DATE_EPOCH = "315532800";
          } ''
            export HOME="$TMPDIR"
            cp -r ${self} src
            chmod -R u+w src
            cd src
            (cd thesis && latexmk -norc -xelatex -interaction=nonstopmode -halt-on-error thesis.tex)
            (cd report && latexmk -norc -xelatex -interaction=nonstopmode -halt-on-error report.tex)
            pdfinfo thesis/thesis.pdf | grep -q "Pages:"
            pdfinfo report/report.pdf | grep -q "Pages:"
            mkdir -p $out
            cp thesis/thesis.pdf report/report.pdf $out/
          '';
        });
    };
}
