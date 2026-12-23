(cl:in-package #:clim-properties)

(define-regression input.editor.counted-kill-then-yank-restores.delete-word
    input.editor.counted-kill-then-yank-restores
  "a " 0 :delete-word)

(define-regression input.editor.commands-match-model.counted-kill-line
    input.editor.commands-match-model
  ((:type #\a) (:command :newline) (:type #\b) (:command :bob) (:counted :kill-line)
   (:command :yank)))

(define-regression input.editor.kill-goes-to-the-front-of-the-ring.after-one-step
    input.editor.kill-goes-to-the-front-of-the-ring
  2 1)

(define-regression input.editor.transpose-permutes-the-text.one-character
    input.editor.transpose-permutes-the-text
  "a" 1)

(define-regression input.editor.transpose-swaps-neighbours.end-of-line
    input.editor.transpose-swaps-neighbours
  "ab
a" 2)

(define-regression input.gestures.every-button-event-can-be-matched.hold
    input.gestures.every-button-event-can-be-matched
  :hold)

(define-regression input.gestures.wildcard-modifiers-match-any-state.no-modifiers
    input.gestures.wildcard-modifiers-match-any-state
  0)

(define-regression input.queue.child-configuration-events-are-kept.simple
    input.queue.child-configuration-events-are-kept
  :simple)

(define-regression input.queue.events-remain-readable-without-a-port.read
    input.queue.events-remain-readable-without-a-port
  :simple :read)

(define-regression input.queue.listen-tells-whether-events-are-queued.empty
    input.queue.listen-tells-whether-events-are-queued
  :simple nil)

(define-regression input.queue.listen-tells-whether-events-are-queued.empty-concurrent
    input.queue.listen-tells-whether-events-are-queued
  :concurrent nil)

(define-regression input.queue.overdue-events-are-released-together.two
    input.queue.overdue-events-are-released-together
  :simple 2)

(define-regression input.queue.typed-peek-discards-other-events.one
    input.queue.typed-peek-discards-other-events
  1)
