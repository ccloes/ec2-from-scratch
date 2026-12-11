#!/usr/bin/env bash
# connect.sh <info|ssh|rdp|verify> <tf|cfn|cdk>
#   info   — show IPs and how to connect
#   ssh    — open an SSH session to the Linux instance
#   rdp    — fetch the Windows Administrator password and write an .rdp file
#   ssm       — Session Manager shell on Linux (no key, no open port)
#   sshproxy  — real SSH to Linux tunnelled through Session Manager
#   rdpproxy  — RDP to Windows tunnelled through Session Manager (localhost:33389)
#   verify — THE FINISH LINE: proves SSH works on Linux and RDP works on Windows
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_student

action="${1:?action}"
method="$(norm_method "${2:?method}")"
WAIT="${WAIT:-600}" # seconds verify will keep retrying while instances boot
RDP_FILE="$ROOT/.keys/$PREFIX-$method.rdp"

lookup() { # os -> "i-123 1.2.3.4" (empty if not running)
  aws ec2 describe-instances \
    --filters "Name=tag:Lab,Values=ec2-lab" "Name=tag:Student,Values=$STUDENT" \
    "Name=tag:Method,Values=$method" "Name=tag:Os,Values=$1" "Name=instance-state-name,Values=running" \
    --query 'Reservations[].Instances[].[InstanceId,PublicIpAddress]' --output text | head -1
}

get_password() { # instance-id -> plaintext Administrator password (empty if not ready)
  aws ec2 get-password-data --instance-id "$1" --priv-launch-key "$KEY_FILE" \
    --query PasswordData --output text 2>/dev/null | grep -v '^None$' || true
}

port_open() { # host port
  if command -v nc >/dev/null 2>&1; then nc -z -w 5 "$1" "$2" >/dev/null 2>&1
  else (exec 3<>"/dev/tcp/$1/$2") >/dev/null 2>&1; fi
}

retry() { # label, cmd...
  local label="$1"; shift
  local end=$((SECONDS + WAIT))
  until "$@"; do
    [ "$SECONDS" -lt "$end" ] || return 1
    say "   … waiting for $label (retrying)"; sleep 15
  done
}

ssh_opts=(-i "$KEY_FILE" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=8)

need_plugin() {
  command -v session-manager-plugin >/dev/null 2>&1 ||
    die "The Session Manager plugin is not installed. Run: make prereqs   (docs/SSM.md)"
}

write_rdp() { # ip
  mkdir -p "$ROOT/.keys"
  printf 'full address:s:%s\nusername:s:Administrator\nprompt for credentials:i:1\n' "$1" >"$RDP_FILE"
}

read -r LID LIP <<<"$(lookup linux)"
read -r WID WIP <<<"$(lookup windows)"
if [ "$action" = "deployed" ]; then [ -n "${LIP:-}${WIP:-}" ]; exit; fi
[ -f "$KEY_FILE" ] || die "Key file $KEY_FILE not found. Run: make key"

case "$action" in
  info)
    say "── $method ──────────────────────────────────────"
    if [ -n "${LIP:-}" ]; then
      say "🐧 Linux   $LID  $LIP"
      say "   SSH : make ssh-${2}      (or: ssh -i .keys/$KEY_NAME.pem ec2-user@$LIP)"
      say "   Web : http://$LIP"
    else say "🐧 Linux   not running"; fi
    if [ -n "${WIP:-}" ]; then
      say "🪟 Windows $WID  $WIP"
      say "   RDP : make rdp-${2}      (prints the Administrator password; Windows needs ~5-10 min after launch)"
    else say "🪟 Windows not running"; fi
    ;;

  ssh)
    [ -n "${LIP:-}" ] || die "No running Linux instance for '$method'. Run the matching *-up target first."
    exec ssh "${ssh_opts[@]}" "ec2-user@$LIP"
    ;;

  rdp)
    [ -n "${WIP:-}" ] || die "No running Windows instance for '$method'. Run the matching *-up target first."
    pw="$(get_password "$WID")"
    [ -n "$pw" ] || die "Windows is still generating its password. Wait a few minutes and retry (make rdp-${2})."
    write_rdp "$WIP"
    say "🪟 Remote Desktop details"
    say "   Host     : $WIP"
    say "   Username : Administrator"
    say "   Password : $pw"
    say "   RDP file : .keys/$PREFIX-$method.rdp"
    say ""
    say "   Windows → run mstsc, paste the host.   macOS → install 'Windows App' (App Store), then: open .keys/$PREFIX-$method.rdp"
    say "   Linux   → Remmina or xfreerdp.          WSL users → use the Windows mstsc app with the host above."
    if [ "$(uname)" = "Darwin" ]; then open "$RDP_FILE" 2>/dev/null || true; fi
    ;;

  ssm)
    [ -n "${LID:-}" ] || die "No running Linux instance for '$method'. Run the matching *-up target first."
    need_plugin
    bash "$ROOT/scripts/quest.sh" award ssm
    say "🔌 Session Manager shell on $LID (no key, no open port). Type 'exit' to leave."
    exec aws ssm start-session --target "$LID"
    ;;

  sshproxy)
    [ -n "${LID:-}" ] || die "No running Linux instance for '$method'. Run the matching *-up target first."
    need_plugin
    bash "$ROOT/scripts/quest.sh" award ssm
    say "🔌 SSH to $LID through Session Manager (uses your key; port 22 does not need to be open)"
    exec ssh -i "$KEY_FILE" -o StrictHostKeyChecking=accept-new \
      -o ProxyCommand="aws ssm start-session --target %h --document-name AWS-StartSSHSession --parameters portNumber=%p" \
      "ec2-user@$LID"
    ;;

  rdpproxy)
    [ -n "${WID:-}" ] || die "No running Windows instance for '$method'. Run the matching *-up target first."
    need_plugin
    port="${LOCAL_RDP_PORT:-33389}"
    pw="$(get_password "$WID")"
    [ -n "$pw" ] || die "Windows is still generating its password. Wait a few minutes and retry (make rdp-ssm-${2})."
    write_rdp "localhost:$port"
    bash "$ROOT/scripts/quest.sh" award ssm
    say "🪟 RDP through Session Manager: keep THIS terminal open, then connect your RDP client to:"
    say "   Host     : localhost:$port"
    say "   Username : Administrator"
    say "   Password : $pw"
    say "   RDP file : .keys/$PREFIX-$method.rdp"
    exec aws ssm start-session --target "$WID" --document-name AWS-StartPortForwardingSession \
      --parameters "{\"portNumber\":[\"3389\"],\"localPortNumber\":[\"$port\"]}"
    ;;

  verify)
    fail=0
    say "🏁 Verifying $method for student '$STUDENT' (will retry up to ${WAIT}s while instances boot)"
    # --- Linux: SSH
    if [ -z "${LIP:-}" ]; then say "❌ Linux instance not running"; fail=1
    else
      if retry "SSH on $LIP" ssh "${ssh_opts[@]}" -o BatchMode=yes "ec2-user@$LIP" true; then
        out=$(ssh "${ssh_opts[@]}" -o BatchMode=yes "ec2-user@$LIP" 'echo "$(whoami)@$(hostname) — $(. /etc/os-release; echo $PRETTY_NAME)"')
        say "✅ SSH works: $out"
        bash "$ROOT/scripts/quest.sh" award ssh
      else say "❌ SSH to $LIP failed (security group? key? try: ssh -v -i .keys/$KEY_NAME.pem ec2-user@$LIP)"; fail=1; fi
      if retry "web server on $LIP" curl -fsS --max-time 5 "http://$LIP" -o /dev/null; then say "✅ Web page is up: http://$LIP"
      else say "⚠️  Web page not responding (nginx may still be installing) — SSH result above is what matters"; fi
    fi
    # --- Windows: RDP
    if [ -z "${WIP:-}" ]; then say "❌ Windows instance not running"; fail=1
    else
      if retry "RDP port 3389 on $WIP" port_open "$WIP" 3389; then say "✅ RDP port 3389 reachable on $WIP"
      else say "❌ Port 3389 not reachable on $WIP"; fail=1; fi
      if retry "Windows password" bash -c "[ -n \"\$(aws ec2 get-password-data --instance-id $WID --priv-launch-key '$KEY_FILE' --query PasswordData --output text 2>/dev/null | grep -v '^None$')\" ]"; then
        write_rdp "$WIP"
        say "✅ Windows Administrator password decrypted — run: make rdp-${2}"
        [ "$fail" = 0 ] && bash "$ROOT/scripts/quest.sh" award rdp
      else say "❌ Windows password not available yet"; fail=1; fi
    fi
    # --- Session Manager (informational: does not fail the run)
    if [ -n "${SSM_PROFILE:-}" ] && [ -n "${LID:-}" ]; then
      ssm_online() { [ "$(aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$LID" --query 'InstanceInformationList[0].PingStatus' --output text 2>/dev/null)" = "Online" ]; }
      if (WAIT=300; retry "Session Manager registration" ssm_online); then
        say "✅ Session Manager sees the Linux instance: try make ssm-${2}, make ssh-ssm-${2}, make rdp-ssm-${2}"
      else say "⚠️  Not registered with Session Manager yet (needs the instance profile + 2-5 min). SSH/RDP above are unaffected."; fi
    fi
    [ "$fail" = 0 ] && say "🎉 $method: you can SSH into Linux and RDP into Windows!" || exit 1
    ;;
  *) die "usage: connect.sh info|ssh|rdp|verify tf|cfn|cdk" ;;
esac
