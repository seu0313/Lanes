import { useEffect, useLayoutEffect, useRef, useState, type KeyboardEvent, type MouseEvent } from 'react';
import { createPortal } from 'react-dom';
import { ChevronLeft, ChevronRight, type LucideIcon } from 'lucide-react';

export type MenuEvent = MouseEvent<HTMLElement> | KeyboardEvent<HTMLElement>;

interface MenuItem {
  label: string;
  icon?: LucideIcon;
  hint?: string;
  danger?: boolean;
  disabled?: boolean;
  action?: () => void;
  items?: MenuItems;
}

export type MenuItems = readonly (MenuItem | null)[];

export interface ContextMenuState {
  title: string;
  items: MenuItems;
  anchor: HTMLElement;
  x: number;
  y: number;
}

export function menuFor(event: MenuEvent, title: string, items: MenuItems): ContextMenuState {
  event.preventDefault();
  event.stopPropagation();
  const origin = event.currentTarget;
  const target = event.target instanceof Element ? event.target.closest<HTMLElement>('button,[tabindex]') : null;
  const anchor = target && origin.contains(target) ? target : origin;
  const rect = anchor.getBoundingClientRect();
  const pointer = 'clientX' in event && (event.clientX !== 0 || event.clientY !== 0);
  return { title, items, anchor, x: pointer ? event.clientX : rect.left, y: pointer ? event.clientY : rect.bottom };
}

export function menuKey(event: KeyboardEvent) {
  return event.key === 'ContextMenu' || (event.shiftKey && event.key === 'F10');
}

export function ContextMenu({ menu, close }: { menu: ContextMenuState; close: (restoreFocus: boolean) => void }) {
  const element = useRef<HTMLDivElement>(null);
  const [stack, setStack] = useState<readonly MenuItem[]>([]);
  const submenu = stack.at(-1);
  const items = submenu?.items ?? menu.items;

  useLayoutEffect(() => {
    const popup = element.current;
    if (!popup) return;
    const margin = 7;
    popup.style.left = `${Math.max(margin, Math.min(menu.x, window.innerWidth - popup.offsetWidth - margin))}px`;
    popup.style.top = `${Math.max(margin, Math.min(menu.y, window.innerHeight - popup.offsetHeight - margin))}px`;
    const first = popup.querySelector<HTMLButtonElement>('[role="menuitem"]:not(:disabled)');
    (first ?? popup).focus({ preventScroll: true });
  }, [menu, items]);

  useEffect(() => {
    const dismiss = (event: PointerEvent) => {
      if (!element.current?.contains(event.target as Node)) close(false);
    };
    const viewportChanged = () => close(false);
    document.addEventListener('pointerdown', dismiss, true);
    window.addEventListener('resize', viewportChanged);
    window.addEventListener('blur', viewportChanged);
    return () => {
      document.removeEventListener('pointerdown', dismiss, true);
      window.removeEventListener('resize', viewportChanged);
      window.removeEventListener('blur', viewportChanged);
    };
  }, [close]);

  function back() { setStack(previous => previous.slice(0, -1)); }

  function choose(item: MenuItem) {
    if (item.items) {
      setStack(previous => [...previous, item]);
    } else {
      close(true);
      item.action?.();
    }
  }

  return createPortal(<div ref={element} role="menu" aria-label={submenu?.label ?? menu.title} tabIndex={-1} className="context-menu"
    style={{ left: menu.x, top: menu.y }} onContextMenu={event => event.preventDefault()} onKeyDown={event => {
      event.stopPropagation();
      const options = Array.from(element.current?.querySelectorAll<HTMLButtonElement>('[role="menuitem"]:not(:disabled)') ?? []);
      const active = options.indexOf(document.activeElement as HTMLButtonElement);
      switch (event.key) {
        case 'Escape':
          event.preventDefault();
          close(true);
          break;
        case 'Tab':
          close(true);
          break;
        case 'ArrowUp':
        case 'ArrowDown':
        case 'Home':
        case 'End': {
          event.preventDefault();
          const next = event.key === 'Home' ? 0 : event.key === 'End' ? options.length - 1
            : (active + (event.key === 'ArrowUp' ? -1 : 1) + options.length) % options.length;
          options[next]?.focus();
          break;
        }
        case 'ArrowRight':
          if (options[active]?.getAttribute('aria-haspopup') === 'menu') {
            event.preventDefault();
            options[active].click();
          }
          break;
        case 'ArrowLeft':
          if (submenu) {
            event.preventDefault();
            back();
          }
          break;
      }
    }}>
    {submenu
      ? <button role="menuitem" className="context-back" onClick={back}><ChevronLeft size={14}/>{submenu.label}</button>
      : <div className="context-title">{menu.title}</div>}
    {items.map((item, index) => {
      if (!item) return <div key={index} role="separator" className="context-separator"/>;
      const Icon = item.icon;
      return <button key={index} role="menuitem" disabled={item.disabled} className={item.danger ? 'danger' : undefined}
        aria-haspopup={item.items ? 'menu' : undefined} onClick={() => choose(item)}>
        <span className="context-icon">{Icon && <Icon size={15}/>}</span>
        <span className="context-label">{item.label}</span>
        {item.hint && <kbd>{item.hint}</kbd>}
        {item.items && <ChevronRight size={13}/>}
      </button>;
    })}
  </div>, document.body);
}
