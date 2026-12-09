import { isLocale, languageNames, localeChoices, localizeDiagnostic, preferredLocale, translator, type Message } from '../src/localization';

const statusLine = document.querySelector<HTMLParagraphElement>('#status')!;
const button = document.querySelector<HTMLButtonElement>('#capture')!;
const language = document.querySelector<HTMLSelectElement>('#language')!;
const start = document.querySelector<HTMLSelectElement>('#start')!;
const end = document.querySelector<HTMLSelectElement>('#end')!;
const startLabel = document.querySelector<HTMLSpanElement>('#start-label')!;
const endLabel = document.querySelector<HTMLSpanElement>('#end-label')!;
const selection = document.querySelector<HTMLDivElement>('#selection')!;
const download = document.querySelector<HTMLAnchorElement>('#download')!;

let busy = false;
let url: string | undefined;
let locale = preferredLocale([...(navigator.languages ?? []), navigator.language]);
let languageChanged = false;
let status: Message = 'Select one or two frames, variants, or component instances.';
let problem: string | undefined;

const send = (pluginMessage: object) => parent.postMessage({ pluginMessage }, '*');

function renderStatus() {
  const t = translator(locale);
  statusLine.textContent = problem === undefined ? t(status) : localizeDiagnostic(t, problem);
}

function changeStatus(next: Message) {
  status = next;
  problem = undefined;
  renderStatus();
}

function renderLanguage() {
  const t = translator(locale);
  document.documentElement.lang = locale;
  document.title = t('Motion Studio Importer');
  language.value = locale;
  language.setAttribute('aria-label', t('Language'));
  startLabel.textContent = t('Start state');
  endLabel.textContent = t('End state');
  const empty = end.options.item(0);
  if (empty?.value === '') empty.textContent = t('No end state');
  button.textContent = t('Prepare scene');
  download.textContent = t('Download scene');
  renderStatus();
}

language.replaceChildren(...localeChoices.map(choice => {
  const option = new Option(languageNames[choice], choice);
  option.lang = choice;
  return option;
}));
language.addEventListener('change', () => {
  if (!isLocale(language.value)) return;
  locale = language.value;
  languageChanged = true;
  renderLanguage();
  send({ type: 'locale', locale });
});
renderLanguage();

window.addEventListener('message', event => {
  if (event.source !== parent) return;
  const message = event.data?.pluginMessage;
  if (message?.type === 'locale' && !languageChanged && isLocale(message.locale)) {
    locale = message.locale;
    renderLanguage();
  } else if (message?.type === 'selection') {
    const frames: { id: string; name: string }[] = message.frames;
    selection.hidden = !frames.length;
    start.replaceChildren(...frames.map(frame => new Option(frame.name, frame.id)));
    end.replaceChildren(new Option(translator(locale)('No end state'), ''), ...frames.map(frame => new Option(frame.name, frame.id)));
    if (frames.length === 2) end.selectedIndex = 2;
    button.disabled = busy || !frames.length;
    if (!busy) changeStatus(frames.length ? 'Export your selection to open it in Motion Studio.'
      : 'Select one or two frames, variants, or component instances.');
  } else if (message?.type === 'result') {
    busy = false;
    button.disabled = selection.hidden;
    if (url) URL.revokeObjectURL(url);
    url = URL.createObjectURL(new Blob([JSON.stringify(message.file, null, 2)], { type: 'application/json' }));
    download.href = url;
    download.download = (String(message.file.name).trim().toLowerCase().replace(/[^\p{L}\p{N}_-]+/gu, '-') || 'scene') + '.motion-scene.json';
    download.hidden = false;
    changeStatus('Open the downloaded scene in the Motion Studio web editor.');
  } else if (message?.type === 'error') {
    busy = false;
    button.disabled = selection.hidden;
    problem = message.message;
    renderStatus();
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
  changeStatus('Preparing layer previews…');
  send({ type: 'capture', start: start.value, end: end.value || undefined });
});
window.addEventListener('unload', () => { if (url) URL.revokeObjectURL(url); });
send({ type: 'ready' });
