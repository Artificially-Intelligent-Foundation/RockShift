const { ipcRenderer, contextBridge } = require("electron");
contextBridge.exposeInMainWorld("fx", { send: (ev) => ipcRenderer.send("ev", ev) });
