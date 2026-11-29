/** @type {import('tailwindcss').Config} */
module.exports = {
    // build.js is scanned too: it generates the module table rows and menu items
    content: ["./src/**/*.{html,js}", "./script.js", "./scripts/build.js"],
    theme: {
        extend: {
            // System font stacks only: no web fonts to download, nothing leaves the visitor's browser
            fontFamily: {
                sans: ['ui-sans-serif', 'system-ui', '-apple-system', 'BlinkMacSystemFont', '"Segoe UI"', 'Roboto', '"Helvetica Neue"', 'Arial', '"Noto Sans"', 'sans-serif'],
                mono: ['ui-monospace', 'SFMono-Regular', 'Menlo', 'Monaco', 'Consolas', '"Liberation Mono"', '"Courier New"', 'monospace'],
            },
        },
    },
    plugins: [],
}
