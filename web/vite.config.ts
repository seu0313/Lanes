import { defineConfig, searchForWorkspaceRoot } from 'vite';

export default defineConfig({
  base: './',
  build: { outDir: 'dist/demo' },
  server: { fs: { allow: [searchForWorkspaceRoot('.'), '../shared'] } },
});
