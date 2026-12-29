# Read nvfetcher's fetchurl arguments without fetching anything at evaluation time.
let
  sources = import ./_sources/generated.nix;
  args = builtins.mapAttrs (name: _:
    if name == "fetchurl"
    then source: source
    else throw "Android release sources must use fetch.url (got ${name})") (builtins.functionArgs sources);
in
  sources args
