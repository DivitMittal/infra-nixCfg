# Cucuto (app.mauri.cucuto) declarative sound packs, repositories, and
# per-contact voice/ringtone routing for M1.
# Applied by `nix run .#m1-cucuto -- --serial SERIAL plan|apply|dump`.
#
# Per-contact assignments live in `infra-nixCfg-secrets` (`flake.cucuto.contacts`)
# so personal contact names/keys stay out of this public repo.
{
  pkgs,
  flake,
  # Checks run on CI, which can't have the FLACs below: build the same packs
  # from a generated tone instead (see checks.m1-cucuto in ../enum.nix).
  placeholderAudio ? false,
}: let
  requireAudio = args:
    if placeholderAudio
    then
      pkgs.runCommand "placeholder-${args.name}" {nativeBuildInputs = [pkgs.ffmpeg-headless];} ''
        ffmpeg -v error -f lavfi -i "sine=frequency=440:duration=30" -c:a flac -f flac "$out"
      ''
    else pkgs.requireFile args;

  # Non-redistributable FLACs pinned by hash only:
  # `nix-store --add-fixed sha256 <name>` once per controller.
  polyphiaGoat = requireAudio {
    name = "polyphia-goat.flac";
    hash = "sha256-BnlckJkpDkpxBwlW7IINfhIvQsheC74Cbnku4wVoOGk=";
    message = "Add Polyphia - G.O.A.T. (FLAC) with: nix-store --add-fixed sha256 polyphia-goat.flac";
  };

  polyphiaGoose = requireAudio {
    name = "polyphia-goose.flac";
    hash = "sha256-1fJ5+hLpidSZ4OBvpu1Qt1SiUva20tNSa2x0UQjfurc=";
    message = "Add Polyphia - Goose (FLAC) with: nix-store --add-fixed sha256 polyphia-goose.flac";
  };

  mkPolyphiaPack = {
    slug,
    id,
    name,
    characterId,
    characterName,
    color,
    source,
    start ? 0,
    clipDuration ? 1.75,
    clipFade ? 0.25,
    ringtoneDuration ? 24.0,
    ringtoneFade ? 0.8,
  }: let
    packJson = pkgs.writeText "pack-${slug}.json" (builtins.toJSON {
      formatVersion = 1;
      inherit id name;
      version = "1.0.0";
      author = "DivitMittal";
      license = "UNLICENSED";
      description = "Custom ${name} notification hit and call ringtone.";
      cover = "cover.svg";
      tags = ["polyphia" "guitar" "custom"];
      characters = [
        {
          id = characterId;
          name = characterName;
          sprite = "characters/${characterId}/sprite.svg";
          seedColor = color;
          tags = ["polyphia"];
          clips = [
            {
              file = "characters/${characterId}/clips/riff-hit.ogg";
              label = "${characterName} riff";
              weight = 1;
            }
          ];
          ringtones = [
            {
              file = "characters/${characterId}/ringtones/intro.ogg";
              label = "${characterName} intro";
              loop = {
                startMs = 0;
                endMs = builtins.floor (ringtoneDuration * 1000);
              };
            }
          ];
        }
      ];
    });
    badgeSvg = pkgs.writeText "${slug}.svg" ''
      <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
        <rect width="64" height="64" rx="14" fill="#0B0F14"/>
        <circle cx="32" cy="32" r="20" fill="none" stroke="${color}" stroke-width="4"/>
        <path d="M26 22 L44 32 L26 42 Z" fill="${color}"/>
      </svg>
    '';
    clipFadeStart = builtins.toString (clipDuration - clipFade);
    ringtoneFadeStart = builtins.toString (ringtoneDuration - ringtoneFade);
  in
    pkgs.runCommand "cucuto-pack-${slug}" {
      nativeBuildInputs = [pkgs.ffmpeg-headless];
    } ''
      mkdir -p "$out/characters/${characterId}/clips" "$out/characters/${characterId}/ringtones"
      cp ${packJson} "$out/pack.json"
      cp ${badgeSvg} "$out/cover.svg"
      cp ${badgeSvg} "$out/characters/${characterId}/sprite.svg"

      ffmpeg -v error -i ${source} \
        -ss ${builtins.toString start} -t ${builtins.toString clipDuration} \
        -af "afade=t=out:st=${clipFadeStart}:d=${builtins.toString clipFade}" \
        -c:a libopus -b:a 128k "$out/characters/${characterId}/clips/riff-hit.ogg"

      ffmpeg -v error -i ${source} \
        -ss ${builtins.toString start} -t ${builtins.toString ringtoneDuration} \
        -af "afade=t=out:st=${ringtoneFadeStart}:d=${builtins.toString ringtoneFade}" \
        -c:a libopus -b:a 160k "$out/characters/${characterId}/ringtones/intro.ogg"
    '';
in {
  enable = true;

  settings = {
    routing_enabled = true;
    onboarding_completed = true;
    first_voice_celebrated = true;
    status_celebrated = true;
  };

  repositories = [
    {
      url = "https://cucuto.mauri.app/repo/index.json";
      name = "Cucuto demo packs";
      isDefault = true;
      enabled = true;
      authType = "NONE";
    }
  ];

  packs = {
    polyphia-goat.path = mkPolyphiaPack {
      slug = "polyphia-goat";
      id = "dev.divit.polyphia.goat";
      name = "Polyphia - G.O.A.T.";
      characterId = "goat";
      characterName = "G.O.A.T.";
      color = "#00E5FF";
      source = polyphiaGoat;
      start = 0;
      clipDuration = 1.75;
    };

    polyphia-goose.path = mkPolyphiaPack {
      slug = "polyphia-goose";
      id = "dev.divit.polyphia.goose";
      name = "Polyphia - Goose";
      characterId = "goose";
      characterName = "Goose";
      color = "#FF4081";
      source = polyphiaGoose;
      start = 0.35;
      clipDuration = 1.80;
    };
  };

  contacts = flake.inputs.infra-nixCfg-secrets.cucuto.contacts or {};
}
