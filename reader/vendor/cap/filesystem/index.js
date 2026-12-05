/* 本地补丁：npm dist 的相对导入无后缀（./web、./definitions），静态服务器会 404；已补 .js 后缀。原生端不受影响（原生走 native 实现）。 */
import { registerPlugin } from '@capacitor/core';
const Filesystem = registerPlugin('Filesystem', {
    web: () => import('./web.js').then(m => new m.FilesystemWeb()),
});
export * from './definitions.js';
export { Filesystem };
//# sourceMappingURL=index.js.map