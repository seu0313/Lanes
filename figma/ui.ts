const statusLine = document.querySelector<HTMLParagraphElement>('#status')!;
const button = document.querySelector<HTMLButtonElement>('#capture')!;
const start = document.querySelector<HTMLSelectElement>('#start')!;
const end = document.querySelector<HTMLSelectElement>('#end')!;
const selection = document.querySelector<HTMLDivElement>('#selection')!;
const download = document.querySelector<HTMLAnchorElement>('#download')!;

let busy = false;
let url: string | undefined;

const send = (pluginMessage: object) => parent.postMessage({ pluginMessage }, '*');

window.addEventListener('message', event => {
  if (event.source !== parent) return;
  const message = event.data?.pluginMessage;
  if (message?.type === 'selection') {
    const frames: { id: string; name: string }[] = message.frames;
    selection.hidden = !frames.length;
    start.replaceChildren(...frames.map(frame => new Option(frame.name, frame.id)));
    end.replaceChildren(new Option('No end state', ''), ...frames.map(frame => new Option(frame.name, frame.id)));
    if (frames.length === 2) end.selectedIndex = 2;
    button.disabled = busy || !frames.length;
    if (!busy) statusLine.textContent = frames.length ? 'Export your selection to open it in Motion Studio.'
      : 'Select one or two frames, variants, or component instances.';
  } else if (message?.type === 'result') {
    busy = false;
    button.disabled = selection.hidden;
    if (url) URL.revokeObjectURL(url);
    url = URL.createObjectURL(new Blob([JSON.stringify(message.file, null, 2)], { type: 'application/json' }));
    download.href = url;
    download.download = (String(message.file.name).trim().toLowerCase().replace(/[^\p{L}\p{N}_-]+/gu, '-') || 'scene') + '.motion-scene.json';
    download.hidden = false;
    statusLine.textContent = 'Open the downloaded scene in the Motion Studio web editor.';
  } else if (message?.type === 'error') {
    busy = false;
    button.disabled = selection.hidden;
    statusLine.textContent = message.message;
  }
});

start.addEventListener('change', () => {
  if (end.value === start.value) end.value = Array.from(end.options).find(option => option.value && option.value !== start.value)?.value ?? '';
});
end.addEventListener('change', () => {
  if (end.value && end.value === start.value) start.value = Array.from(start.options).find(option => option.value !== end.value)?.value ?? start.value;
});
button.addEventListener('click', () => {
  busy = true;
  button.disabled = true;
  download.hidden = true;
  statusLine.textContent = 'Preparing layer previews…';
  send({ type: 'capture', start: start.value, end: end.value || undefined });
});
window.addEventListener('unload', () => { if (url) URL.revokeObjectURL(url); });
send({ type: 'ready' });
