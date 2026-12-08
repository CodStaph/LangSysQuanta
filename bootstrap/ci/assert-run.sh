#!/usr/bin/env bash
# assert-run.sh — environment-agnostic assertion runner (SD1, F1 diff layer).
#
# Reads the assertion list (bootstrap/ci/assertions.tsv, format v1) and
# executes entries in file order. The SAME list is consumed by:
#   * the QEMU Linux guest  (bootstrap/ci/run-qemu.sh -> guest-run.sh)
#   * the user-mode WSL base under /d/systool/minilinux (its own consumer,
#     decision 24 of the WSL1 baseline: dual-run per-assertion diff == 0).
# This script is the reference consumer; it must run on POSIX sh + coreutils
# (bash, grep, cmp, od, head, wc, test) with NO python, NO jq, NO readelf.
#
# Output contract (the diff-layer interface):
#   stdout: one line per entry:  "<id> PASS" | "<id> FAIL: <reason>"
#           plus a summary line: "assert-run: <group-filter> N entries, P pass, F fail"
#   exit code: number of failing entries (non-zero = at least one failure).
# Optional --report FILE appends the same "<id> PASS|FAIL" lines, so a full
# pipeline run (several --group invocations sharing one report file) yields a
# single per-assertion result stream for environment diffing.
#
# Usage:
#   assert-run.sh [--list FILE] [--group NAME ...] [--report FILE]
#                 [--map TOKEN=VALUE ...] [--quiet]
#
#   --list     assertion list (default: <repo>/bootstrap/ci/assertions.tsv)
#   --group    run only entries whose group column matches (repeatable; the
#              special name "all" disables filtering)
#   --report   append per-entry results to FILE (created if missing)
#   --map      replace argv tokens TOKEN -> VALUE before execution
#              (environment adaptation, e.g. ./bootstrap/seed/seed -> seed.exe
#              on a Windows host; assertions stay environment-pure)
#   --id       run only the entry with this id (repeatable; takes precedence
#              over --group; used for single-entry re-verification)
#   --quiet    suppress the per-entry stdout stream (summary still prints)
#
# Format v1 (see the header of assertions.tsv for the normative schema):
#   columns:  id  kind  group  f1..f5 (tab-separated; trailing '-' = unset)
#   kinds:
#     run      f1=argv (space-split tokens)  f2=rc(=N|ne0|gt0)
#              f3=stdout(eq:literal|re:ERE|eq: for the empty string)
#              f4=logre(re:ERE, matched against stdout+stderr; multiple
#                       patterns separated by ';;', ALL must match)
#              f5=post(nonempty:path)
#     write    f1=path  f2=content as a printf(1) FORMAT string
#     copy     f1=src  f2=dst
#     delete   f1=path
#     file_eq  f1=path_a  f2=path_b           (cmp -s)
#     nonempty f1=path                         (test -s)
#     elf_exec f1=path                          (ELF magic + e_type == ET_EXEC)
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

LIST="$ROOT/bootstrap/ci/assertions.tsv"
REPORT=""
QUIET=0
declare -a SEL_GROUPS=()
declare -a SEL_IDS=()
declare -a MAP_KEYS=()
declare -a MAP_VALS=()

want_entry() { # id group -> filter decision
    local id="$1" g="$2" want
    if [ "${#SEL_IDS[@]}" -gt 0 ]; then
        for want in "${SEL_IDS[@]}"; do [ "$want" = "$id" ] && return 0; done
        return 1
    fi
    if [ "${#SEL_GROUPS[@]}" -eq 0 ]; then return 0; fi
    for want in "${SEL_GROUPS[@]}"; do
        [ "$want" = "all" ] && return 0
        [ "$want" = "$g" ] && return 0
    done
    return 1
}

while [ $# -gt 0 ]; do
    case "$1" in
        --list)   LIST="$2"; shift 2 ;;
        --report) REPORT="$2"; shift 2 ;;
        --group)  SEL_GROUPS+=("$2"); shift 2 ;;
        --id)     SEL_IDS+=("$2"); shift 2 ;;
        --map)
            case "$2" in
                *=*) MAP_KEYS+=("${2%%=*}"); MAP_VALS+=("${2#*=}") ;;
                *)   printf 'assert-run: bad --map %s\n' "$2" >&2; exit 2 ;;
            esac
            shift 2 ;;
        --quiet)  QUIET=1; shift ;;
        *) printf 'assert-run: unknown arg %s\n' "$1" >&2; exit 2 ;;
    esac
done

[ -r "$LIST" ] || { printf 'assert-run: list not readable: %s\n' "$LIST" >&2; exit 2; }

map_token() {
    local t="$1" i
    for i in "${!MAP_KEYS[@]}"; do
        [ "$t" = "${MAP_KEYS[$i]}" ] && { printf '%s' "${MAP_VALS[$i]}"; return; }
    done
    printf '%s' "$t"
}

emit() { # id verdict detail
    if [ "$QUIET" -eq 1 ]; then
        [ "$2" = FAIL ] && printf '%s FAIL: %s\n' "$1" "$3" >&2
    else
        if [ "$2" = FAIL ]; then
            printf '%s FAIL: %s\n' "$1" "$3"
        else
            printf '%s PASS\n' "$1"
        fi
    fi
    if [ -n "$REPORT" ]; then
        printf '%s %s\n' "$1" "$2" >>"$REPORT"
    fi
}

PASS_N=0
FAIL_N=0
TOTAL_N=0

# --- kind implementations ------------------------------------------------

# run entry: argv tokens in $REPLY_F1 (space-split), expectations in F2..F5.
do_run() { # id f1..f5
    local id="$1" argv="$2" rc_exp="$3" out_exp="$4" log_exp="$5" post="$6"
    local -a cmd=() tok
    local out err rc combined
    for tok in $argv; do cmd+=("$(map_token "$tok")"); done
    if [ "${#cmd[@]}" -eq 0 ]; then
        emit "$id" FAIL "empty argv"; return 1
    fi
    err="$(mktemp "${TMPDIR:-/tmp}/assert-run.XXXXXX")"
    out="$( "${cmd[@]}" 2>"$err" )"
    rc=$?
    if [ "$rc_exp" != "-" ]; then
        case "$rc_exp" in
            =*)  [ "$rc" -eq "${rc_exp#=}" ] || { emit "$id" FAIL "rc=$rc want ${rc_exp#=}"; rm -f "$err"; return 1; } ;;
            ne0) [ "$rc" -ne 0 ]            || { emit "$id" FAIL "rc=$rc want !=0"; rm -f "$err"; return 1; } ;;
            gt0) [ "$rc" -gt 0 ]            || { emit "$id" FAIL "rc=$rc want >0";  rm -f "$err"; return 1; } ;;
            *)   emit "$id" FAIL "bad rc spec $rc_exp"; rm -f "$err"; return 1 ;;
        esac
    fi
    if [ "$out_exp" != "-" ]; then
        case "$out_exp" in
            eq:*) [ "$out" = "${out_exp#eq:}" ] || { emit "$id" FAIL "stdout mismatch"; rm -f "$err"; return 1; } ;;
            re:*) printf '%s\n' "$out" | grep -Eq -- "${out_exp#re:}" \
                      || { emit "$id" FAIL "stdout pattern miss"; rm -f "$err"; return 1; } ;;
            *)    emit "$id" FAIL "bad stdout spec"; rm -f "$err"; return 1 ;;
        esac
    fi
    if [ "$log_exp" != "-" ] && [ "$log_exp" != "" ]; then
        combined="$(printf '%s\n%s' "$out" "$(cat "$err" 2>/dev/null)")"
        local pat
        local IFS_bak="$IFS"
        local rest="${log_exp#re:}"
        while [ -n "$rest" ]; do
            pat="${rest%%;;*}"
            [ "$pat" = "$rest" ] && rest="" || rest="${rest#*;;}"
            printf '%s\n' "$combined" | grep -Eq -- "$pat" \
                || { emit "$id" FAIL "log pattern miss: $pat"; IFS="$IFS_bak"; rm -f "$err"; return 1; }
        done
        IFS="$IFS_bak"
    fi
    if [ "$post" != "-" ] && [ "$post" != "" ]; then
        case "$post" in
            nonempty:*) [ -s "${post#nonempty:}" ] || { emit "$id" FAIL "artifact empty: ${post#nonempty:}"; rm -f "$err"; return 1; } ;;
            *) emit "$id" FAIL "bad post spec $post"; rm -f "$err"; return 1 ;;
        esac
    fi
    rm -f "$err"
    emit "$id" PASS ""
    return 0
}

do_write() { # id path content
    printf "$3" > "$2" && emit "$1" PASS "" || emit "$1" FAIL "write $2"
}

do_copy() { # id src dst
    cp -- "$2" "$3" 2>/dev/null && emit "$1" PASS "" || emit "$1" FAIL "copy $2 -> $3"
}

do_delete() { # id path
    rm -f -- "$2" && emit "$1" PASS "" || emit "$1" FAIL "delete $2"
}

do_file_eq() { # id a b
    cmp -s -- "$2" "$3" && emit "$1" PASS "" || emit "$1" FAIL "file differ: $2 vs $3"
}

do_nonempty() { # id path
    [ -s "$2" ] && emit "$1" PASS "" || emit "$1" FAIL "empty: $2"
}

do_elf_exec() { # id path (ELF magic 7f 45 4c 46 + e_type ET_EXEC at offset 16)
    local hex
    hex="$(head -c 20 -- "$2" 2>/dev/null | od -An -v -tx1 | tr -d ' \n')"
    if [ "${#hex}" -ge 36 ] && [ "${hex:0:8}" = "7f454c46" ] && [ "${hex:32:4}" = "0200" ]; then
        emit "$1" PASS ""
    else
        emit "$1" FAIL "not a static ET_EXEC ELF: $2"
    fi
}

# --- main loop ------------------------------------------------------------

FILTER_DESC="${SEL_GROUPS[*]:-${SEL_IDS[*]:-all}}"
while IFS=$'\t' read -r id kind group f1 f2 f3 f4 f5 _extra || [ -n "$id" ]; do
    case "$id" in ''|'#'*) continue ;; esac
    want_entry "$id" "$group" || continue
    [ "${f1:-}" = "" ] && f1="-"
    [ "${f2:-}" = "" ] && f2="-"
    [ "${f3:-}" = "" ] && f3="-"
    [ "${f4:-}" = "" ] && f4="-"
    [ "${f5:-}" = "" ] && f5="-"
    TOTAL_N=$((TOTAL_N + 1))
    ok=1
    case "$kind" in
        run)       do_run "$id" "$f1" "$f2" "$f3" "$f4" "$f5" || ok=0 ;;
        write)     do_write "$id" "$f1" "$f2" || ok=0 ;;
        copy)      do_copy "$id" "$f1" "$f2" || ok=0 ;;
        delete)    do_delete "$id" "$f1" || ok=0 ;;
        file_eq)   do_file_eq "$id" "$f1" "$f2" || ok=0 ;;
        nonempty)  do_nonempty "$id" "$f1" || ok=0 ;;
        elf_exec)  do_elf_exec "$id" "$f1" || ok=0 ;;
        *)         emit "$id" FAIL "unknown kind: $kind"; ok=0 ;;
    esac
    if [ "$ok" -eq 1 ]; then PASS_N=$((PASS_N + 1)); else FAIL_N=$((FAIL_N + 1)); fi
done < "$LIST"

printf 'assert-run: %s %d entries, %d pass, %d fail\n' "$FILTER_DESC" "$TOTAL_N" "$PASS_N" "$FAIL_N"
if [ "$FAIL_N" -gt 0 ]; then
    exit $(( FAIL_N > 125 ? 125 : FAIL_N ))
fi
exit 0
