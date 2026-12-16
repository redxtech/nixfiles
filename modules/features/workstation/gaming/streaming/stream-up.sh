#!/usr/bin/env bash
set -euo pipefail

output="${1:?missing primary output name}"

ensure_idle_inhibit() {
  if ! systemctl --user is-active --quiet vibepollo-idle-inhibit.service; then
    systemctl --user reset-failed vibepollo-idle-inhibit.service 2>/dev/null || true
    systemd-run --user \
      --unit=vibepollo-idle-inhibit \
      --collect \
      --property=PartOf=vibepollo.service \
      --description="Vibepollo stream idle inhibitor" \
      "$(command -v systemd-inhibit)" \
      --what=idle \
      --who="Vibepollo" \
      --why="Active Moonlight stream" \
      --mode=block \
      "$(command -v sleep)" infinity
  fi
}

has_active_connection() {
  local base_port="${VIBEPOLLO_PORT:-47989}"
  local video_port=$((base_port + 9))
  local control_port=$((base_port + 10))
  local audio_port=$((base_port + 11))
  local rtsp_port=$((base_port + 21))

  if ss -Huln "sport = :${video_port} or sport = :${control_port} or sport = :${audio_port}" | grep -q .; then
    return 0
  fi

  if ss -Htn state established "sport = :${rtsp_port}" | grep -q .; then
    return 0
  fi

  return 1
}

resize_output_if_needed() {
  local w="${SUNSHINE_CLIENT_WIDTH:-}"
  local h="${SUNSHINE_CLIENT_HEIGHT:-}"
  local fps

  if [ -z "$w" ] || [ -z "$h" ]; then
    return 0
  fi

  fps="$(LC_NUMERIC=C printf '%.0f' "${SUNSHINE_CLIENT_FPS:-60}")"

  local outputs_json target_mode
  outputs_json="$(umbriel outputs --json)"

  # Only switch modes when the client requests a different resolution that the
  # monitor advertises; native resolution requests stay untouched to avoid blinking.
  target_mode="$(
    jq -r --arg out "$output" --argjson w "$w" --argjson h "$h" --argjson fps "$fps" '
      (.[] | select(.name == $out)) as $o |
      if ($o == null) or ($o.modes | any(.current and .width == $w and .height == $h)) then
        empty
      else
        [ $o.modes[] | select(.width == $w and .height == $h) ] as $matching |
        if ($matching | length) > 0 then
          (
            [ $matching[] | select(.refresh_mhz >= ($fps * 1000)) ]
            | sort_by(.refresh_mhz)
            | first
          ) // ($matching | sort_by(.refresh_mhz) | last)
          | "\(.width)x\(.height)@\(.refresh_mhz / 1000)"
        else
          empty
        end
      end
    ' <<< "$outputs_json"
  )"

  if [ -z "$target_mode" ]; then
    return 0
  fi

  # umbriel config set parses values as TOML, so string modes must be quoted.
  umbriel config set "output.${output}.mode" "\"${target_mode}\""

  # Wait briefly for DRM mode-set to publish before KMS capture opens the output.
  for _ in {1..40}; do
    if current_outputs="$(umbriel outputs --json 2>/dev/null)" && jq -e \
      --arg out "$output" --argjson w "$w" --argjson h "$h" '
        any(.[]; .name == $out and (.modes | any(.current and .width == $w and .height == $h)))
      ' <<< "$current_outputs" >/dev/null; then
      break
    fi
    sleep 0.05
  done
}

if has_active_connection; then
  ensure_idle_inhibit
  exit 0
fi

resize_output_if_needed

# Focus the trailing empty unnamed workspace on the primary output so streamed
# apps stay isolated from named workspaces and prune automatically once empty.
target_ws="$(
  umbriel workspaces --json | jq -r --arg out "$output" '
    [ .[] | select(.output == $out and .named == false and .occupied == false) ]
    | last
    | .index // empty
  '
)"

if [ -n "$target_ws" ]; then
  umbriel msg workspace-switch "$target_ws" --output "$output"
fi

ensure_idle_inhibit
