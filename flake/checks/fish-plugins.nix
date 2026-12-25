_: {
  # The fish plugins nvfetcher updates run code in every shell, so load them the
  # way home/tty does before an update can merge.
  perSystem = {
    lib,
    pkgs,
    ...
  }: let
    sources = import ../../pkgs/_sources/generated.nix {inherit (pkgs) fetchurl fetchFromGitHub;};
    plugins = map (source: source.src) (lib.attrValues (lib.filterAttrs (name: _: lib.hasPrefix "fish-" name) sources));

    load = pkgs.writeText "load-plugins.fish" ''
      for plugin in ${lib.escapeShellArgs plugins}
        test -d $plugin/functions; and set --prepend fish_function_path $plugin/functions
        for file in $plugin/conf.d/*.fish
          source $file
        end
      end
      # Same bindings as home/tty/find/fzf.nix.
      fzf_configure_bindings --variables=\ev --processes=\ep --git_status=\es --git_log=\el --history=\er --directory=\ef
      or exit 1

      set --local missing 0
      for function in _fifc _fzf_search_{directory,git_log,git_status,history,processes,variables} _puffer_fish_expand_dot
        if not bind | string match --quiet --regex -- "\b$function\b"
          echo "no key runs $function"
          set missing 1
        end
      end
      test $missing -eq 0; or exit 1

      # fzf.fish before v12 ran code from file names while previewing them.
      set --global fzf_preview_file_cmd ${lib.getExe' pkgs.coreutils "cat"}
      set --local crafted "x';touch executed;'"
      echo contents >$crafted
      set --local preview (_fzf_preview_file $crafted)
      if test -e executed; or test "$preview" != contents
        echo "previewing a file ran code from its name"
        exit 1
      end
    '';
  in {
    checks.fish-plugins =
      pkgs.runCommandLocal "fish-plugins" {
        nativeBuildInputs = [pkgs.bat pkgs.fd pkgs.fish pkgs.fzf];
      } ''
        export HOME=$TMPDIR
        find ${lib.escapeShellArgs plugins} \( -path '*/conf.d/*.fish' -o -path '*/functions/*.fish' \) -print0 |
          xargs -0 -n 1 fish --no-config --no-execute
        fish --no-config --interactive --command 'source ${load}' </dev/null 2>stderr || { cat stderr; exit 1; }
        if [ -s stderr ]; then
          cat stderr
          exit 1
        fi
        touch $out
      '';
  };
}
