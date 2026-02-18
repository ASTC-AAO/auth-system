/** @type {import('tailwindcss').Config} */
export default {
  content: [
    "./index.html",
    "./src/**/*.{js,ts,jsx,tsx}",
  ],
  theme: {
    extend: {
      colors: {
        // Warm, editorial palette
        cream: {
          50: '#fefdfb',
          100: '#fdf9f3',
          200: '#faf3e6',
          300: '#f5e9d4',
          400: '#ecd9b8',
        },
        ink: {
          50: '#f7f7f7',
          100: '#e3e3e3',
          200: '#c8c8c8',
          300: '#a4a4a4',
          400: '#818181',
          500: '#666666',
          600: '#515151',
          700: '#434343',
          800: '#383838',
          900: '#313131',
          950: '#1a1a1a',
        },
        accent: {
          DEFAULT: '#c9553d',
          light: '#e07a5f',
          dark: '#a33926',
        },
        success: {
          DEFAULT: '#4a7c59',
          light: '#6b9b7a',
        },
        warning: {
          DEFAULT: '#d4a574',
          light: '#e8c9a0',
        },
      },
      fontFamily: {
        serif: ['Georgia', 'Cambria', '"Times New Roman"', 'Times', 'serif'],
        sans: ['Inter', 'system-ui', '-apple-system', 'sans-serif'],
        mono: ['JetBrains Mono', 'Fira Code', 'monospace'],
      },
      typography: {
        DEFAULT: {
          css: {
            maxWidth: 'none',
            color: '#313131',
            a: {
              color: '#c9553d',
              '&:hover': {
                color: '#a33926',
              },
            },
          },
        },
      },
    },
  },
  plugins: [],
}
