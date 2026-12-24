# LightningDSP (com.lightning.dsp) declarative settings and EQ presets
# (`nix run .#m1-lightningdsp -- --serial SERIAL plan|apply`).
#
# Presets migrated from the previous RootlessJamesDSP backup (Zero & Voice).
let
  commonDisabled = {
    dsp_compander = {
      compander_enable = false;
      compander_timeconstant = 0.22;
      compander_tftransforms = "0";
    };
    dsp_ddc = {
      ddc_file = "";
      ddc_enable = false;
    };
    dsp_convolver = {
      convolver_mode = "0";
      convolver_enable = false;
      convolver_file = "";
      convolver_adv_imp = "-80;-100;0;0;0;0";
    };
    dsp_liveprog = {
      liveprog_file = "";
      liveprog_enable = false;
    };
    dsp_tube = {
      tube_drive = 2.0;
      tube_enable = false;
    };
    dsp_stereowide = {
      stereowide_mode = 60.0;
      stereowide_enable = false;
    };
    dsp_crossfeed = {
      bs2b_crossfeed_mode = "5";
    };
    dsp_reverb = {
      reverb_preset = "15";
    };
    dsp_graphiceq = {
      geq_enable = false;
    };
  };
in {
  enable = true;
  settings = {
    appearance_pure_black = true;
    appearance_app_theme = "MONET";
    appearance_theme_mode = "0";
    appearance_show_icons = true;
    appearance_nav_hide = false;
    exclude_app_from_recents = false;
  };
  activePreset = "Voice";
  prunePresets = true;
  presets = {
    Zero =
      commonDisabled
      // {
        dsp_output_control = {
          output_postgain = -3.1572773;
          limiter_threshold = -0.1;
          limiter_release = 47.01352;
        };
        dsp_bass = {
          bass_enable = false;
          bass_max_gain = 5.0516434;
        };
        dsp_equalizer = {
          eq_enable = true;
          eq_filter_type = "0";
          eq_interpolation = "0";
          eq_bands = "25.0;40.0;63.0;100.0;160.0;250.0;400.0;630.0;1000.0;1600.0;2500.0;4000.0;6300.0;10000.0;16000.0;1.591702938079834;3.504366874694824;3.524017810821533;2.3679041862487793;0.0703125;0.0234375;0.3504366874694824;0.4257638454437256;-0.41266393661499023;-0.9923586845397949;-1.3828125;-6.884279251098633;-5.092795372009277;-2.744542121887207;0.8842792510986328";
        };
      };
    Voice =
      commonDisabled
      // {
        dsp_output_control = {
          output_postgain = 15.0;
          limiter_threshold = -0.1;
          limiter_release = 47.01352;
        };
        dsp_bass = {
          bass_enable = false;
          bass_max_gain = 8.300469;
        };
        dsp_equalizer = {
          eq_enable = true;
          eq_filter_type = "0";
          eq_interpolation = "0";
          eq_bands = "25.0;40.0;63.0;100.0;160.0;250.0;400.0;630.0;1000.0;1600.0;2500.0;4000.0;6300.0;10000.0;16000.0;0.0;0.0;0.0;0.0;0.0;0.0;0.0;0.0;4.300218343734741;4.696506500244141;5.353050470352173;5.62336277961731;5.099344968795776;0.05895209312438965;-0.06550168991088867";
        };
      };
  };
}
