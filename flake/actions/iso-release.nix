{
  common-actions,
  common-permissions,
  environment,
  ...
}: {
  # Imperative-only ISO release workflow.
  # Builds minimal installer ISOs on native runners (x86_64-linux for
  # iso/l1n-iso, aarch64-linux for as-iso) and attaches them + SHA-256
  # checksums to a GitHub Release (with optional Cloudflare R2 upload).
  flake.actions-nix.workflows.".github/workflows/iso-release.yml" = {
    on = {
      workflow_dispatch = {
        inputs = {
          tag = {
            description = "Release tag (e.g. iso-2027-01-02)";
            required = true;
            type = "string";
          };
          targets = {
            description = "ISO target(s) to build";
            required = true;
            type = "choice";
            default = "all";
            options = [
              "all"
              "iso"
              "l1n-iso"
              "as-iso"
            ];
          };
          upload_r2 = {
            description = "Also upload built ISOs to Cloudflare R2";
            required = false;
            type = "boolean";
            default = false;
          };
        };
      };
    };

    jobs = {
      prepare = {
        runs-on = "ubuntu-latest";
        timeout-minutes = 5;
        permissions =
          common-permissions
          // {
            contents = "write";
          };
        outputs = {
          tag = "\${{ steps.select.outputs.tag }}";
          targets = "\${{ steps.select.outputs.targets }}";
        };
        steps = [
          {
            name = "Validate tag, select targets, and ensure draft release exists";
            id = "select";
            env = {
              GH_TOKEN = "\${{ github.token }}";
              GH_REPO = "\${{ github.repository }}";
              TAG_INPUT = "\${{ inputs.tag }}";
              TARGETS_INPUT = "\${{ inputs.targets }}";
              COMMIT_SHA = "\${{ github.sha }}";
            };
            run = ''
              set -euo pipefail
              if [[ ! "$TAG_INPUT" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
                echo "::error::Invalid release tag '$TAG_INPUT'"
                exit 1
              fi

              case "$TARGETS_INPUT" in
                all)
                  targets='[{"target":"iso","runner":"ubuntu-latest"},{"target":"l1n-iso","runner":"ubuntu-latest"},{"target":"as-iso","runner":"ubuntu-24.04-arm"}]'
                  ;;
                iso|l1n-iso)
                  targets=$(jq -cn --arg t "$TARGETS_INPUT" '[{target:$t,runner:"ubuntu-latest"}]')
                  ;;
                as-iso)
                  targets='[{"target":"as-iso","runner":"ubuntu-24.04-arm"}]'
                  ;;
                *)
                  echo "::error::Unknown ISO target '$TARGETS_INPUT'"
                  exit 1
                  ;;
              esac

              # Create a draft release upfront so parallel matrix jobs can upload
              # directly with --clobber without racing on release creation.
              if ! gh release view "$TAG_INPUT" >/dev/null 2>&1; then
                gh release create "$TAG_INPUT" \
                  --target "$COMMIT_SHA" \
                  --title "$TAG_INPUT" \
                  --draft \
                  --generate-notes
              fi

              echo "tag=$TAG_INPUT" >> "$GITHUB_OUTPUT"
              echo "targets=$targets" >> "$GITHUB_OUTPUT"
            '';
          }
        ];
      };

      build-iso = {
        name = "Build \${{ matrix.entry.target }}";
        needs = ["prepare"];
        inherit environment;
        runs-on = "\${{ matrix.entry.runner }}";
        timeout-minutes = 90;
        permissions =
          common-permissions
          // {
            contents = "write";
          };
        strategy = {
          fail-fast = false;
          matrix.entry = "\${{ fromJSON(needs.prepare.outputs.targets) }}";
        };
        steps =
          common-actions
          ++ [
            {
              name = "Free disk space on Linux runner";
              run = "sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /opt/hostedtoolcache/CodeQL";
            }
            {
              name = "Build ISO and checksum";
              id = "build";
              env.TARGET = "\${{ matrix.entry.target }}";
              run = ''
                set -euo pipefail
                nix -vL build --accept-flake-config ".#nixosConfigurations.$TARGET.config.system.build.isoImage" --show-trace -o "result-$TARGET" $LOCAL_OVERRIDES

                iso_file=$(find "result-$TARGET/iso" -name "*.iso" | head -1)
                if [[ -z "$iso_file" ]]; then
                  echo "::error::No ISO produced for $TARGET"
                  exit 1
                fi
                iso_name=$(basename "$iso_file")
                iso_size=$(stat -Lc%s "$iso_file")
                sha_file="$iso_name.sha256"
                (cd "$(dirname "$iso_file")" && sha256sum "$iso_name") > "$sha_file"

                {
                  echo "iso_file=$iso_file"
                  echo "iso_name=$iso_name"
                  echo "iso_size=$iso_size"
                  echo "sha_file=$sha_file"
                } >> "$GITHUB_OUTPUT"
                echo "Built $iso_name ($iso_size bytes)"
              '';
            }
            {
              name = "Upload ISO to Cloudflare R2";
              "if" = "inputs.upload_r2";
              env = {
                TAG = "\${{ needs.prepare.outputs.tag }}";
                ISO_FILE = "\${{ steps.build.outputs.iso_file }}";
                ISO_NAME = "\${{ steps.build.outputs.iso_name }}";
                SHA_FILE = "\${{ steps.build.outputs.sha_file }}";
                AWS_ACCESS_KEY_ID = "\${{ secrets.R2_ACCESS_KEY_ID }}";
                AWS_SECRET_ACCESS_KEY = "\${{ secrets.R2_SECRET_ACCESS_KEY }}";
                R2_ACCOUNT_ID = "\${{ secrets.R2_ACCOUNT_ID }}";
                R2_BUCKET = "\${{ secrets.R2_BUCKET }}";
              };
              run = ''
                set -euo pipefail
                aws s3 cp "$ISO_FILE" "s3://$R2_BUCKET/$TAG/$ISO_NAME" \
                  --endpoint-url "https://$R2_ACCOUNT_ID.r2.cloudflarestorage.com"
                aws s3 cp "$SHA_FILE" "s3://$R2_BUCKET/$TAG/$ISO_NAME.sha256" \
                  --endpoint-url "https://$R2_ACCOUNT_ID.r2.cloudflarestorage.com"
              '';
            }
            {
              name = "Upload assets to GitHub Release";
              env = {
                GH_TOKEN = "\${{ github.token }}";
                GH_REPO = "\${{ github.repository }}";
                TAG = "\${{ needs.prepare.outputs.tag }}";
                ISO_FILE = "\${{ steps.build.outputs.iso_file }}";
                ISO_NAME = "\${{ steps.build.outputs.iso_name }}";
                ISO_SIZE = "\${{ steps.build.outputs.iso_size }}";
                SHA_FILE = "\${{ steps.build.outputs.sha_file }}";
                UPLOAD_R2 = "\${{ inputs.upload_r2 }}";
              };
              run = ''
                set -euo pipefail
                # GitHub Releases enforces a strict 2 GiB (2147483648 bytes) per-asset cap.
                max_bytes=2147483648
                if (( ISO_SIZE >= max_bytes )); then
                  if [[ "$UPLOAD_R2" == "true" ]]; then
                    echo "::warning::$ISO_NAME is $ISO_SIZE bytes (>= 2 GiB); uploading checksum only to GitHub Release"
                    gh release upload "$TAG" "$SHA_FILE" --clobber
                    exit 0
                  fi
                  echo "::error::$ISO_NAME is $ISO_SIZE bytes (>= 2 GiB GitHub Releases per-asset limit). Re-run with upload_r2=true or shrink the ISO."
                  exit 1
                fi

                gh release upload "$TAG" "$ISO_FILE" "$SHA_FILE" --clobber
              '';
            }
          ];
      };

      publish = {
        needs = ["prepare" "build-iso"];
        runs-on = "ubuntu-latest";
        timeout-minutes = 5;
        permissions =
          common-permissions
          // {
            contents = "write";
          };
        steps = [
          {
            name = "Publish GitHub Release";
            env = {
              GH_TOKEN = "\${{ github.token }}";
              GH_REPO = "\${{ github.repository }}";
              TAG = "\${{ needs.prepare.outputs.tag }}";
            };
            run = ''
              set -euo pipefail
              gh release edit "$TAG" --draft=false
            '';
          }
        ];
      };
    };
  };
}
