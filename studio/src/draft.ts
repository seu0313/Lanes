import type { Project } from './project';

const storeName = 'drafts';
const activeProject = 'active-project';
let database: Promise<IDBDatabase> | undefined;

function openDrafts() {
  if (!database) {
    database = new Promise((resolve, reject) => {
      const request = indexedDB.open('motion-studio', 1);
      request.onupgradeneeded = () => request.result.createObjectStore(storeName);
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
      request.onblocked = () => reject(new Error('The draft database could not open.'));
    });
  }
  return database;
}

export async function readDraft(): Promise<Project | undefined> {
  const db = await openDrafts();
  return new Promise((resolve, reject) => {
    const request = db.transaction(storeName, 'readonly').objectStore(storeName).get(activeProject);
    request.onsuccess = () => {
      const value: Project | undefined = request.result;
      resolve(value?.kind === 'motion-project' && value.version === 1 ? value : undefined);
    };
    request.onerror = () => reject(request.error);
  });
}

export async function writeDraft(project: Project): Promise<void> {
  const db = await openDrafts();
  return new Promise((resolve, reject) => {
    const transaction = db.transaction(storeName, 'readwrite');
    transaction.oncomplete = () => resolve();
    transaction.onabort = () => reject(transaction.error);
    transaction.objectStore(storeName).put(project, activeProject);
  });
}
