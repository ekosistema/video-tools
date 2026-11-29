#!/bin/bash
# Video Tools 3.0 — Bash completions
# Source this file in your ~/.bashrc:
#   source /path/to/completions/video-tools.bash

_video_tools_completions() {
    local cur prev words cword
    _init_completion -n : 2>/dev/null || {
        cur="${COMP_WORDS[COMP_CWORD]}"
        prev="${COMP_WORDS[COMP_CWORD-1]}"
    }

    local global_opts="-v --verbose -q --quiet --no-color --dry-run --json --pipe --parallel --force --out-dir --hwaccel -r --recursive -V --version -h --help"

    if [ "$COMP_CWORD" -eq 1 ]; then
        local commands
        commands=$(compgen -W "split merge remove-audio extract-audio randomize convert-prores trim speed compress crop resize stabilize thumbnail info gif rotate watermark subtitles normalize-audio remove-silence watch run-job preset config history doctor" -- "$cur")
        COMPREPLY=($(compgen -W "$global_opts $commands" -- "$cur"))
        return
    fi

    # Value completion for global options that take one
    case "$prev" in
        --hwaccel) COMPREPLY=($(compgen -W "off auto nvenc videotoolbox qsv" -- "$cur")); return ;;
    esac

    case "${COMP_WORDS[1]}" in
        split)
            case "$prev" in
                -i|-o|-t) COMPREPLY=($(compgen -f -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -t --by-size --scenes --threshold -h" -- "$cur")) ;;
            esac ;;
        merge)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -o --reencode -h" -- "$cur")) ;;
            esac ;;
        remove-audio|extract-audio|randomize|convert-prores)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -o -h" -- "$cur")) ;;
            esac ;;
        trim)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                -s|-e) COMPREPLY=($(compgen -W "00:30 01:00 02:00 10 30 60 90 120" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -s -e -o --reencode -h" -- "$cur")) ;;
            esac ;;
        speed)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                -f) COMPREPLY=($(compgen -W "0.25 0.5 1.5 2.0 4.0 8.0" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -f -o -h" -- "$cur")) ;;
            esac ;;
        compress)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                -q) COMPREPLY=($(compgen -W "18 23 28 35 42" -- "$cur")) ;;
                --preset) COMPREPLY=($(compgen -W "ultrafast fast medium slow veryslow" -- "$cur")) ;;
                --profile) COMPREPLY=($(compgen -W "web whatsapp discord archive" -- "$cur")) ;;
                --target-size) COMPREPLY=($(compgen -W "10M 25M 50M 100M 200M" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -q -o --target-size --h265 --no-h265 --preset --profile -h" -- "$cur")) ;;
            esac ;;
        info)
            case "$prev" in
                -i) COMPREPLY=($(compgen -f -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -h" -- "$cur")) ;;
            esac ;;
        gif)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                --format) COMPREPLY=($(compgen -W "gif webp" -- "$cur")) ;;
                --fps) COMPREPLY=($(compgen -W "8 10 12 15 24 30" -- "$cur")) ;;
                --width) COMPREPLY=($(compgen -W "240 320 480 640 800 0" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -o -s -e --fps --width --format -h" -- "$cur")) ;;
            esac ;;
        rotate)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                -a) COMPREPLY=($(compgen -W "90 180 270 hflip vflip" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -a -o -h" -- "$cur")) ;;
            esac ;;
        watermark)
            case "$prev" in
                -i|-o|-w) COMPREPLY=($(compgen -f -- "$cur")) ;;
                --position) COMPREPLY=($(compgen -W "tl tr bl br center" -- "$cur")) ;;
                --opacity) COMPREPLY=($(compgen -W "0.3 0.5 0.8 1" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -w -o --position --margin --size --opacity -h" -- "$cur")) ;;
            esac ;;
        subtitles)
            case "$prev" in
                -i|-o|-s) COMPREPLY=($(compgen -f -- "$cur")) ;;
                --lang) COMPREPLY=($(compgen -W "eng spa fra deu ita por" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -s -o --burn --lang -h" -- "$cur")) ;;
            esac ;;
        normalize-audio)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                --target) COMPREPLY=($(compgen -W "-14 -16 -23" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -o --target --true-peak --lra -h" -- "$cur")) ;;
            esac ;;
        remove-silence)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                --threshold) COMPREPLY=($(compgen -W "-30 -35 -40 -50" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -o --threshold --min-silence --padding -h" -- "$cur")) ;;
            esac ;;
        crop)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                -w|-h) COMPREPLY=($(compgen -W "640 720 960 1080 1280 1920" -- "$cur")) ;;
                -x|-y) COMPREPLY=($(compgen -W "0 100 200 500" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -w -h -x -y -o" -- "$cur")) ;;
            esac ;;
        resize)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                -w|-h) COMPREPLY=($(compgen -W "480 640 720 1080 1440 1920 2160" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -w -h -o --keep-ar -h" -- "$cur")) ;;
            esac ;;
        stabilize)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                --shakiness) COMPREPLY=($(compgen -W "1 3 5 7 10" -- "$cur")) ;;
                --accuracy) COMPREPLY=($(compgen -W "1 5 10 15" -- "$cur")) ;;
                --smoothing) COMPREPLY=($(compgen -W "5 10 15 20 30" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -o --shakiness --accuracy --smoothing -h" -- "$cur")) ;;
            esac ;;
        thumbnail)
            case "$prev" in
                -i|-o) COMPREPLY=($(compgen -f -- "$cur")) ;;
                -t) COMPREPLY=($(compgen -W "00:05 00:10 00:30 01:00 10 30 60" -- "$cur")) ;;
                -s) COMPREPLY=($(compgen -W "320x240 640x360 1280x720" -- "$cur")) ;;
                --count) COMPREPLY=($(compgen -W "1 3 5 10" -- "$cur")) ;;
                --format) COMPREPLY=($(compgen -W "jpg png" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i -t -s -o --count --format -h" -- "$cur")) ;;
            esac ;;
        watch)
            local cmds="split merge trim speed compress crop resize stabilize thumbnail"
            case "$prev" in
                -i) COMPREPLY=($(compgen -d -- "$cur")) ;;
                watch) COMPREPLY=($(compgen -W "$cmds" -- "$cur")) ;;
                *) COMPREPLY=($(compgen -W "-i" -- "$cur")) ;;
            esac ;;
        preset)
            case "$prev" in
                preset) COMPREPLY=($(compgen -W "save load run list delete" -- "$cur")) ;;
                delete|load) COMPREPLY=($(compgen -f -X '!*.conf' -- "$cur")) ;;
                *) ;;
            esac ;;
        run-job)
            COMPREPLY=($(compgen -f -- "$cur"))
            ;;
        history)
            COMPREPLY=($(compgen -W "--rerun --clear" -- "$cur"))
            ;;
        config)
            case "$prev" in
                config) COMPREPLY=($(compgen -W "show set unset" -- "$cur")) ;;
                unset) COMPREPLY=($(compgen -W "output-dir parallel crf prefer-h265 hwaccel" -- "$cur")) ;;
                set) COMPREPLY=($(compgen -W "output-dir parallel crf prefer-h265 hwaccel" -- "$cur")) ;;
                *) ;;
            esac ;;
        *)
            COMPREPLY=($(compgen -W "$global_opts" -- "$cur"))
            ;;
    esac
}

complete -F _video_tools_completions video-tools
