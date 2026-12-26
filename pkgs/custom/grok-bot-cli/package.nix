# grok-bot-cli (`gbot`): manage Grok Bot agents, groups, and messages from the
# terminal (https://github.com/ScriptedAlchemy/grok-bot-cli).
# The npm tarball ships a prebuilt, dependency-free `dist/`; building from
# source needs devDependencies from pkg.pr.new, so we repackage the tarball.
{
  lib,
  stdenvNoCC,
  sources,
  makeWrapper,
  nodejs_22,
  ...
}:
stdenvNoCC.mkDerivation {
  pname = "grok-bot-cli";
  inherit (sources.grok-bot-cli) version src;

  nativeBuildInputs = [makeWrapper];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib/grok-bot-cli $out/bin
    cp -r . $out/lib/grok-bot-cli
    for b in gbot:dist/bin/gbot.mjs grok-bot:dist/bin/gbot.mjs gbot-install:dist/bin/gbot-install.js; do
      makeWrapper ${lib.getExe nodejs_22} $out/bin/''${b%%:*} \
        --add-flags $out/lib/grok-bot-cli/''${b#*:}
    done
    runHook postInstall
  '';

  meta = {
    description = "CLI for Grok Bot agents, groups, threads, and skills";
    homepage = "https://github.com/ScriptedAlchemy/grok-bot-cli";
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
    mainProgram = "gbot";
  };
}
