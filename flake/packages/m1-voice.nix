_: {
  perSystem = {pkgs, ...}: let
    src = ../../hosts/android/M1/voice;
    sdk = name: sha256:
      pkgs.fetchurl {
        url = "https://dl.google.com/android/repository/${name}.zip";
        inherit sha256;
      };
    platform = sdk "platform-35_r02" "0988cacad01b38a18a47bac14a0695f246bc76c1b06c0eeb8eb0dc825ab0c8e0";
    tools = sdk "build-tools_r35_macosx" "530cdbd1ec315e1477624d7ed2f0f2962108d69f36eddba5894cef9ea2cedb48";
    apk =
      pkgs.runCommand "m1-local-voice" {
        nativeBuildInputs = [pkgs.unzip pkgs.zip pkgs.jdk21];
      } ''
        unzip -q ${platform} android-35/android.jar
        unzip -q ${tools}
        mkdir classes dex "$out"
        jar=$PWD/android-35/android.jar
        android-15/aapt2 compile --dir ${src + "/res"} -o resources.zip
        android-15/aapt2 link -I "$jar" --manifest ${src + "/AndroidManifest.xml"} -o base.apk resources.zip
        javac -encoding UTF-8 --release 8 -classpath "$jar" -d classes ${src + "/src"}/dev/divit/localvoice/*.java
        java -cp android-15/lib/d8.jar com.android.tools.r8.D8 --min-api 29 --lib "$jar" --output dex classes/dev/divit/localvoice/*.class
        touch -t 200001010000 dex/classes.dex
        zip -Xjq base.apk dex/classes.dex
        android-15/zipalign -f 4 base.apk "$out/unsigned.apk"
        cp android-15/lib/apksigner.jar "$out/"
      '';
  in {
    packages = pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-darwin") {
      m1-voice-apk = apk;
      m1-voice = pkgs.writeShellApplication {
        name = "m1-voice";
        runtimeInputs = [pkgs.android-tools pkgs.jdk21 pkgs.openssl pkgs.coreutils pkgs.gnugrep pkgs.python3];
        runtimeEnv.VOICE_PREFS = "${src + "/voice_prefs.py"}";
        runtimeEnv.VOICE_APK = "${apk}";
        text = builtins.readFile (src + "/deploy.sh");
      };
    };
  };
}
