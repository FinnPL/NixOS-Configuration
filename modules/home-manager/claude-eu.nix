# claude-eu: Claude Code on Amazon Bedrock with EU routing and only models that run with zero data retention.
# Its AWS keys are 1h STS credentials from Vault (aws/creds/bedrock, vault/aws.tf in Homelab-Setup).
# Needs the homelab module for VAULT_ADDR and a Vault login (`homelab login`).
# Every start first checks the account (`claude-eu --check` prints the report) and refuses to run if a check fails.
{
  config,
  lib,
  pkgs,
  ...
}: let
  region = "eu-central-1";

  models = {
    opus = "eu.anthropic.claude-opus-4-6-v1";
    sonnet = "eu.anthropic.claude-sonnet-4-6";
    haiku = "eu.anthropic.claude-haiku-4-5-20251001-v1:0";
  };

  # EU only
  euRegions = ["eu-central-1" "eu-north-1" "eu-south-1" "eu-south-2" "eu-west-1" "eu-west-3"];

  credentials = pkgs.writeShellApplication {
    name = "claude-eu-aws-credentials";
    runtimeInputs = [pkgs.vault-bin pkgs.jq];
    text = ''
      export VAULT_ADDR=${config.home.sessionVariables.VAULT_ADDR}
      vault read -format=json aws/creds/bedrock | jq '{Credentials: {
        AccessKeyId: .data.access_key,
        SecretAccessKey: .data.secret_key,
        SessionToken: .data.security_token,
        Expiration: (now + .lease_duration - 60 | floor | todate)
      }}'
    '';
  };

  zdrCheck = pkgs.writeShellApplication {
    name = "claude-eu-zdr-check";
    runtimeInputs = [credentials pkgs.awscli2 pkgs.jq];
    text = ''
      unset AWS_PROFILE AWS_BEARER_TOKEN_BEDROCK
      export AWS_REGION=${region}

      # claude-eu captures the report and prints it on stderr.
      if [[ -z ''${NO_COLOR-} ]] && { [[ -t 1 ]] || [[ -t 2 ]]; }; then
        pass=$'\e[32m✓\e[0m' fail=$'\e[31m✗\e[0m'
      else
        pass='✓' fail='✗'
      fi

      if ! creds=$(claude-eu-aws-credentials 2>/dev/null); then
        echo "$fail no AWS keys from Vault (run: homelab login)"
        exit 1
      fi
      AWS_ACCESS_KEY_ID=$(jq -r .Credentials.AccessKeyId <<<"$creds")
      AWS_SECRET_ACCESS_KEY=$(jq -r .Credentials.SecretAccessKey <<<"$creds")
      AWS_SESSION_TOKEN=$(jq -r .Credentials.SessionToken <<<"$creds")
      export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN

      reason() { grep -m1 . <<<"$1" | sed -E 's/^aws: \[ERROR\]: An error occurred //; s/User: [^ ]+ is //' | cut -c1-140; }

      retention() {
        local mode
        if ! mode=$(aws bedrock get-account-data-retention --query mode --output text 2>&1); then
          echo "$fail retention mode unreadable: $(reason "$mode")"
        elif [[ $mode == none ]]; then
          echo "$pass retention mode none in ${region}"
        else
          echo "$fail retention mode is $mode in ${region}"
        fi
      }

      logging() {
        local config
        if ! config=$(aws bedrock get-model-invocation-logging-configuration --output json 2>&1); then
          echo "$fail invocation logging unreadable: $(reason "$config")"
        elif [[ -z $config ]] || jq -e '.loggingConfig == null' <<<"$config" >/dev/null; then
          echo "$pass invocation logging off in ${region}"
        else
          echo "$fail invocation logging is on in ${region}"
        fi
      }

      routing() {
        local arns outside
        if ! arns=$(aws bedrock get-inference-profile --inference-profile-identifier "$1" --query 'models[].modelArn' --output json 2>&1); then
          echo "$fail $1 unreadable: $(reason "$arns")"
          return
        fi
        outside=$(jq -r --argjson eu '${builtins.toJSON euRegions}' '[.[] | split(":")[3] | select(. as $r | $eu | index($r) | not)] | unique | join(" ")' <<<"$arns")
        if [[ -z $outside ]]; then
          echo "$pass $1 routes only to EU regions"
        else
          echo "$fail $1 also routes to $outside"
        fi
      }

      out=$(mktemp -d)
      trap 'rm -rf "$out"' EXIT
      retention >"$out/1" &
      logging >"$out/2" &
      n=3
      for profile in ${lib.escapeShellArgs (lib.attrValues models)}; do
        routing "$profile" >"$out/$n" &
        n=$((n + 1))
      done
      wait

      cat "$out"/*
      if grep -qF "$fail" "$out"/*; then
        exit 1
      fi
    '';
  };

  settings = pkgs.writeText "claude-eu-settings.json" (builtins.toJSON {
    awsCredentialExport = "${credentials}/bin/claude-eu-aws-credentials";
    # /model otherwise lists every Bedrock model Claude Code knows.
    availableModels = lib.attrValues models;
  });

  claude-eu = pkgs.writeShellApplication {
    name = "claude-eu";
    text = ''
      if [[ ''${1-} == --check ]]; then
        exec ${zdrCheck}/bin/claude-eu-zdr-check
      fi
      if ! report=$(${zdrCheck}/bin/claude-eu-zdr-check); then
        printf 'claude-eu: not starting, zero data retention is not confirmed:\n%s\n' "$report" >&2
        exit 1
      fi

      # Credentials or a model from the calling shell would bypass the pins below.
      unset AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_BEARER_TOKEN_BEDROCK
      unset ANTHROPIC_MODEL ANTHROPIC_BEDROCK_BASE_URL

      export CLAUDE_CONFIG_DIR="$HOME/.claude-eu"
      export CLAUDE_CODE_USE_BEDROCK=1
      export AWS_REGION=${region}
      export ANTHROPIC_BEDROCK_REGION_PREFIX=eu
      export ANTHROPIC_DEFAULT_MODEL=${models.opus}
      export ANTHROPIC_DEFAULT_OPUS_MODEL=${models.opus}
      export ANTHROPIC_DEFAULT_SONNET_MODEL=${models.sonnet}
      export ANTHROPIC_DEFAULT_HAIKU_MODEL=${models.haiku}
      # A model Bedrock rejects fails the request instead of switching to another model.
      export CLAUDE_CODE_DISABLE_MODEL_ACCESS_FALLBACK=1
      # No telemetry, error reports or /feedback transcripts to Anthropic.
      export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1

      exec claude --settings ${settings} "$@"
    '';
  };
in {
  home.packages = [claude-eu];
}
