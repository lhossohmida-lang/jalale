/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{js,jsx}'],
  theme: {
    extend: {
      colors: {
        // نفس الزوج «الرملي» في التطبيق — الموقع والتطبيق هوية واحدة.
        sand: { light: '#F6E3D2', gold: '#EFE0C0', accent: '#B07A46' },
        ink: { DEFAULT: '#243138', soft: '#5B6B74' },
      },
      fontFamily: { arabic: ['Amiri', 'serif'] },
    },
  },
  plugins: [],
};
