// Browser build, injected before the trusted plugin's own scripts.
(() => {
  "use strict";
  const pending = new Map();
  const listeners = new Set();
  const streams = new Map();
  let nextId = 0;
  let disposed = false;

  function error(code) {
    return Object.assign(new Error(code), { code });
  }

  function request(method, params) {
    if (disposed || !window.ZoraBridge) return Promise.reject(error("HOST_DISCONNECTED"));
    if (pending.size >= 8) return Promise.reject(error("BUSY"));
    const id = String(++nextId);
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        pending.delete(id);
        reject(error("TIMEOUT"));
      }, 15000);
      pending.set(id, { method, resolve, reject, timer });
      try {
        window.ZoraBridge.postMessage(JSON.stringify({ version: 1, request_id: id, method, params }));
      } catch {
        clearTimeout(timer);
        pending.delete(id);
        reject(error("HOST_DISCONNECTED"));
      }
    });
  }

  function receive(message) {
    if (disposed || message?.version !== 1) return;
    if (message.request_id) {
      const item = pending.get(message.request_id);
      if (!item) return;
      pending.delete(message.request_id);
      clearTimeout(item.timer);
      if (message.error) return item.reject(error(message.error.code));
      if (item.method === "agent.startTask") streams.set(message.result.taskId, 0);
      item.resolve(message.result);
      return;
    }
    const { stream_id: taskId, type, seq } = message;
    if (!streams.has(taskId) || seq !== streams.get(taskId) + 1) return;
    if (type === "agent.delta") streams.set(taskId, seq);
    else streams.delete(taskId);
    const event = Object.freeze({ taskId, type, seq, text: message.text, code: message.code });
    for (const listener of listeners) {
      try { listener(event); } catch { /* Keep other subscriptions alive. */ }
    }
  }

  function dispose() {
    disposed = true;
    for (const item of pending.values()) {
      clearTimeout(item.timer);
      item.reject(error("HOST_DISCONNECTED"));
    }
    pending.clear();
    streams.clear();
    listeners.clear();
  }

  window.addEventListener("pagehide", dispose, { once: true });
  Object.defineProperty(window, "__zoraReceive", { value: receive });
  const ready = request("hello", {});
  const agent = Object.freeze({
    async startTask({ actionId, input }) {
      await ready;
      return request("agent.startTask", { action_id: actionId, input });
    },
    async cancel(taskId) {
      await ready;
      return request("agent.cancel", { task_id: taskId });
    },
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    }
  });
  Object.defineProperty(window, "zora", { value: Object.freeze({
    ready, workspace: Object.freeze({ getContext: () => ready }), agent
  }) });
})();
