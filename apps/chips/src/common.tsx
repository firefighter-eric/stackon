import {
  useEffect,
  useRef,
  type ReactNode,
  type PointerEvent as ReactPointerEvent,
} from "react";
import { ChevronLeft, X } from "lucide-react";
import { cardFaces, suits } from "./game.ts";
export function Frame({
  title,
  onClose,
  onBack,
  angle = 0,
  children,
  kind = "",
}: {
  title: string;
  onClose: () => void;
  onBack?: () => void;
  angle?: number;
  children: ReactNode;
  kind?: string;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const dialog = ref.current!;
    dialog.showModal();
    return () => dialog.close();
  }, []);
  return (
    <dialog
      className={`panel ${kind} ${angle % 180 ? "side-panel" : ""}`}
      style={{ transform: `rotate(${angle}deg)` }}
      ref={ref}
      aria-label={title}
      onCancel={(e) => {
        e.preventDefault();
        onClose();
      }}
    >
      <header>
        {onBack && (
          <button className="round back" onClick={onBack} aria-label="返回">
            <ChevronLeft />
          </button>
        )}
        <h2>{title}</h2>
        <button className="round close" onClick={onClose} aria-label="关闭">
          <X />
        </button>
      </header>
      {children}
    </dialog>
  );
}
export function Card({
  value,
  illustrated = false,
}: {
  value: number;
  illustrated?: boolean;
}) {
  const suit = Math.floor(value / 13);
  const face = cardFaces[value % 13];
  return (
    <span
      className={`card ${suit === 1 || suit === 2 ? "red" : ""}`}
      role={illustrated ? "img" : undefined}
      aria-label={
        illustrated ? ["黑桃", "红心", "方块", "梅花"][suit] + face : undefined
      }
    >
      <b>{face}</b>
      <i>{suits[suit]}</i>
      {illustrated && <b aria-hidden="true">{face}</b>}
    </span>
  );
}
export function Chips({ value, index }: { value: number; index: number }) {
  return (
    <span
      className="token"
      style={{ backgroundImage: `url(./art/chip-${index % 4}.webp)` }}
    >
      {value}
    </span>
  );
}

// Pointer capture keeps a push local even outside the original button.
// A click also supports keyboard/assistive activation without a drag.
export function Push({
  children,
  angle,
  submit,
  className = "",
  disabled = false,
  label,
}: {
  children: ReactNode;
  angle: number;
  submit: () => void;
  className?: string;
  disabled?: boolean;
  label?: string;
}) {
  const gesture = useRef<{
    id: number;
    x: number;
    y: number;
    moved: boolean;
    ready: boolean;
  } | null>(null);
  const suppress = useRef(false);
  function clear(el: HTMLButtonElement) {
    el.style.removeProperty("--pull");
    el.classList.remove("held", "armed");
    gesture.current = null;
  }
  function down(e: ReactPointerEvent<HTMLButtonElement>) {
    if (e.button !== 0 || !e.isPrimary || gesture.current) return;
    suppress.current = false;
    e.currentTarget.setPointerCapture(e.pointerId);
    gesture.current = {
      id: e.pointerId,
      x: e.clientX,
      y: e.clientY,
      moved: false,
      ready: false,
    };
  }
  function drag(e: ReactPointerEvent<HTMLButtonElement>) {
    const g = gesture.current;
    if (!g || g.id !== e.pointerId) return;
    const dx = e.clientX - g.x,
      dy = e.clientY - g.y;
    if (Math.hypot(dx, dy) < 7 && !g.moved) return;
    g.moved = true;
    const theta = (angle * Math.PI) / 180;
    const inward = dx * Math.sin(theta) - dy * Math.cos(theta);
    g.ready =
      inward >= 36 &&
      Math.abs(dx * Math.cos(theta) + dy * Math.sin(theta)) < 85;
    e.currentTarget.classList.add("held");
    e.currentTarget.classList.toggle("armed", g.ready);
    e.currentTarget.style.setProperty(
      "--pull",
      Math.max(0, Math.min(70, inward)) + "px",
    );
  }
  return (
    <button
      className={"push " + className}
      aria-label={label}
      disabled={disabled}
      onPointerDown={down}
      onPointerMove={drag}
      onPointerCancel={(e) => clear(e.currentTarget)}
      onLostPointerCapture={(e) => clear(e.currentTarget)}
      onPointerUp={(e) => {
        const g = gesture.current;
        if (!g || g.id !== e.pointerId) return;
        drag(e);
        suppress.current = g.moved;
        clear(e.currentTarget);
        if (g.ready) submit();
      }}
      onClick={(e) => {
        if (!e.detail || !suppress.current) submit();
        suppress.current = false;
      }}
    >
      {children}
    </button>
  );
}
export function numberValue(value: string) {
  return value === "" ? 0 : Number(value);
}
export function NumberField({
  label,
  value,
  onValue,
  max = 99999999,
  min = 1,
}: {
  label: string;
  value: number;
  onValue: (value: number) => void;
  max?: number;
  min?: number;
}) {
  return (
    <label>
      {label}
      <input
        inputMode="numeric"
        type="number"
        min={min}
        max={max}
        step="1"
        value={value || ""}
        onFocus={(e) => e.currentTarget.select()}
        onChange={(e) => onValue(numberValue(e.currentTarget.value))}
      />
    </label>
  );
}
