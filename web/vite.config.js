import { fileURLToPath, URL } from 'node:url'

import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

// 全部配置项可以在这个地址查看：https://vitejs.dev/config/
export default defineConfig({
  server: {
    host: '0.0.0.0',
    port: 8081,
    strictPort: true,
    proxy: {
      // 终端 websocket 直连后端
      '/admin/terminal/ws': {
        target: 'http://127.0.0.1:14040',
        ws: true,
        changeOrigin: true
      },
      // 后端 contextPath 即 /admin，原样转发，不做前缀重写
      '/admin': {
        target: 'http://127.0.0.1:14040',
        changeOrigin: true
      }
    }
  },
  plugins: [
    vue(),
  ],
  publicDir: 'public',
  resolve: {
    alias: {
      '@': fileURLToPath(new URL('./src', import.meta.url))
    }
  },
  build: {
    // 构建产物直接写入后端 app/web 的 embed 目录
    outDir: '../app/web/dist',
    emptyOutDir: true
  }
})
