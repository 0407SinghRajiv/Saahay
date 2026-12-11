import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

export default defineConfig({
  plugins: [
    react(),
    {
      name: 'authority-default-page',
      configureServer(server) {
        server.middlewares.use((req, res, next) => {
          if (req.url === '/' || req.url === '/index.html') {
            req.url = '/authority.html';
          }
          next();
        });
      }
    }
  ],
  server: {
    host: true,
    port: 5174,
    proxy: {
      '/authorities': 'http://127.0.0.1:8000',
      '/talukas': 'http://127.0.0.1:8000',
      '/all-talukas': 'http://127.0.0.1:8000',
      '/weather': 'http://127.0.0.1:8000',
      '/predict': 'http://127.0.0.1:8000',
      '/metadata': 'http://127.0.0.1:8000',
      '/reverse-geocode': 'http://127.0.0.1:8000',
      '/alerts': 'http://127.0.0.1:8000',
      '/shelters': 'http://127.0.0.1:8000',
      '/resources': 'http://127.0.0.1:8000',
      '/sos': 'http://127.0.0.1:8000',
      '/lost-found': 'http://127.0.0.1:8000',
      '/simulation': 'http://127.0.0.1:8000',
      '/damage-photos': 'http://127.0.0.1:8000',
      '/river-telemetry': 'http://127.0.0.1:8000'
    }
  },
  build: {
    rollupOptions: {
      input: {
        authority: 'authority.html'
      }
    }
  }
});
