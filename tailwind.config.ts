import type { Config } from "tailwindcss";
export default {
  content: ["./src/**/*.{ts,tsx}"],
  theme: { extend: { colors: { ink: "#0b0b0c", gold: "#c9a45c", ivory: "#f6f1e7" } } },
  plugins: [],
} satisfies Config;
