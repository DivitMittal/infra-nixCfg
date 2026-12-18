# grok-bot-cli (`gbot`): manage Grok Bot agents, groups, and messages from the
# terminal (https://github.com/ScriptedAlchemy/grok-bot-cli).
# The npm tarball ships a prebuilt, dependency-free `dist/`; building from
# source needs devDependencies from pkg.pr.new, so we repackage the tarball.
{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  nodejs_22,
  ...
}:
stdenvNoCC.mkDerivation rec {
  pname = "grok-bot-cli";
  version = "0.12.5";

  src = fetchurl {
    url = "https://registry.npmjs.org/grok-bot-cli/-/grok-bot-cli-${version}.tgz";
    hash = "sha512-NkEvKmbCaPf3T4zvRVyqcS1ONgwcLSskec0zhn7thzOuoHhASgg/gIn/vMAF6P+WQ8P4RjSXzrXVCcgSxlcysg==";
  };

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
