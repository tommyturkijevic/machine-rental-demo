import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
// photo.html renders the example condition photos (tools/render_photos.mjs); it is not part of the product build.
export default defineConfig(({ mode }) => ({
  plugins: [react()],
  build: { chunkSizeWarningLimit: 900, rollupOptions: { input: mode === "photos" ? "photo.html" : "index.html" }, outDir: mode === "photos" ? "dist-photos" : "dist" },
}));
