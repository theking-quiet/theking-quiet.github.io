/* 阅读 · Capacitor 插件加载器（ES module）
 *
 * 无打包步骤的手写 JS：插件 ESM 直接以 importmap 引入。
 * - @capacitor/core：vendor/cap/capacitor-core.js（ESM 单文件）
 * - @capawesome/capacitor-file-picker 6.2.0：vendor/cap/file-picker/
 * - @capacitor/filesystem 6.0.4：vendor/cap/filesystem/
 * 加载失败（例如纯网页环境）不阻塞主程序：window.ReaderCap 为 null，
 * app.js 会回落到 <input type=file> 与 IndexedDB。
 * 真机 App 内：Capacitor 原生桥接管插件调用，走系统文件选择器与沙箱。
 */
window.ReaderCap = null;
try {
  const [{ FilePicker }, { Filesystem, Directory }] = await Promise.all([
    import('./vendor/cap/file-picker/index.js'),
    import('./vendor/cap/filesystem/index.js'),
  ]);
  window.ReaderCap = { FilePicker, Filesystem, Directory };
  // 原生环境判定：Capacitor 注入的桥（iOS 真机）才算原生；网页里只是 web 实现。
  const cap = window.Capacitor;
  window.ReaderCap.isNative = !!(cap && typeof cap.isNativePlatform === 'function' && cap.isNativePlatform());
} catch (err) {
  console.warn('[阅读] Capacitor 插件加载失败，已回落到网页导入/存储：', err);
  window.ReaderCap = null;
}
window.dispatchEvent(new Event('readercap-ready'));
