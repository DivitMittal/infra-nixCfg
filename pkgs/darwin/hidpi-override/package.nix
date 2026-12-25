{
  lib,
  python3,
  runCommand,
}:
runCommand "hidpi-override-0.1.0" {
  version = "0.1.0";
  meta = {
    description = "Add HiDPI scaling modes to displays that lack them (non-interactive one-key-hidpi replacement)";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [DivitMittal];
    platforms = lib.platforms.darwin;
    mainProgram = "hidpi-override";
  };
} ''
  mkdir -p $out/bin
  { echo '#!${python3.interpreter}'; cat ${./hidpi-override.py}; } > $out/bin/hidpi-override
  chmod +x $out/bin/hidpi-override
  ${python3.interpreter} -m py_compile $out/bin/hidpi-override
  rm -rf $out/bin/__pycache__
''
