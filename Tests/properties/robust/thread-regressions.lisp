(cl:in-package #:clim-properties)

(define-regression threads.queue.events-arrive-once.producers
  threads.queue.events-arrive-once
  ((:item) (:item) (:item) (:item)) (:read :no-hang))

(define-regression threads.queue.events-arrive-once.kinds
  threads.queue.events-arrive-once
  ((:item :front :motion) (:repaint :item) (:configure :item)) (:listen :read :timeout))

(define-regression threads.queue.timers-arrive-once.schedulers
  threads.queue.timers-arrive-once
  ((0 0 1 0 0 2) (0 1 0 0 0 0) (0 0 0 3 0 0) (1 0 0 0 0 0)) 3)

(define-regression threads.queue.timer-wakes-reader.pin-1
  threads.queue.timer-wakes-reader :read nil 0)

(define-regression threads.queue.timer-wakes-reader.earlier-timer
  threads.queue.timer-wakes-reader :read-or-wait t 0)

(define-regression threads.shared.text-styles.pin-1 threads.shared.text-styles 4)

(define-regression threads.shared.extended-text-styles.pin-1
  threads.shared.extended-text-styles 4)

(define-regression threads.shared.colors.pin-1 threads.shared.colors 4)

(define-regression threads.shared.fonts.pin-1 threads.shared.fonts 4)

(define-regression threads.shared.glyphs.pin-1 threads.shared.glyphs 4)

(define-regression threads.shared.cursors.pin-1 threads.shared.cursors 4)

(define-regression threads.shared.text-style-mappings.pin-1
  threads.shared.text-style-mappings 4)

(define-regression threads.shared.gestures.pin-1 threads.shared.gestures 4)

(define-regression threads.shared.translators.pin-1 threads.shared.translators 4)

(define-regression threads.shared.selections.pin-1 threads.shared.selections 4)

(define-regression threads.frames.fault-does-not-stop-neighbour.pin-1
  threads.frames.fault-does-not-stop-neighbour :command 1)

(define-regression threads.sheets.port-lock-keeps-invariants.focus
  threads.sheets.port-lock-keeps-invariants
  (((:focus 1) (:make :top 0)) ((:disown-from-parent 10) (:focus 0))))

(define-regression threads.sheets.port-lock-keeps-invariants.one-thread
  threads.sheets.port-lock-keeps-invariants
  (((:focus 1) (:disown-from-parent 10) (:focus 0) (:motion 1 1) (:cursor 1 :busy)
    (:disown 0 0 nil))))
