setup() {
    load "helpers"
    setup_libs
}

@test "convert-prores: extension check is case-insensitive" {
    cd "$(mktemp -d)"

    # Simulate the ext check logic
    local ext="MOV"
    ext=$(echo "$ext" | tr '[:upper:]' '[:lower:]')
    [ "$ext" = "mov" ]

    ext="Mov"
    ext=$(echo "$ext" | tr '[:upper:]' '[:lower:]')
    [ "$ext" = "mov" ]

    ext="mov"
    ext=$(echo "$ext" | tr '[:upper:]' '[:lower:]')
    [ "$ext" = "mov" ]
}

@test "convert-prores: non-mov extension is rejected" {
    cd "$(mktemp -d)"

    local ext="mp4"
    ext=$(echo "$ext" | tr '[:upper:]' '[:lower:]')
    [ "$ext" != "mov" ]

    ext="avi"
    ext=$(echo "$ext" | tr '[:upper:]' '[:lower:]')
    [ "$ext" != "mov" ]
}
