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

(define-regression threads.queue.event-wakes-reader.pin-1
  threads.queue.event-wakes-reader :read nil)

(define-regression threads.queue.operations-wait-for-lock.append
  threads.queue.operations-wait-for-lock :append)

(define-regression threads.queue.operations-wait-for-lock.schedule
  threads.queue.operations-wait-for-lock :schedule)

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

(define-regression threads.sheets.port-lock-keeps-invariants.cursor
  threads.sheets.port-lock-keeps-invariants
  (((:motion 41 1) (:disown-from-parent 4))))

(define-regression threads.sheets.port-lock-keeps-invariants.reports
  threads.sheets.port-lock-keeps-invariants
  (((:make :child 28)) ((:move-and-resize 9 -2 0 8 2))))

(define-regression threads.sheets.reports-keep-inner-windows.pin-1
  threads.sheets.reports-keep-inner-windows -2 0 8 2)

(define-regression threads.tables.like-a-hash-table.growing
  threads.tables.like-a-hash-table
  ((:add 0 1) (:add 1 2) (:add 2 3) (:add 3 4) (:add 4 5) (:add 5 6)
   (:add 6 7) (:add 7 8) (:add 8 9) (:add 9 1) (:add 10 2) (:add 11 3)
   (:add 12 4) (:add 13 5) (:add 14 6) (:add 15 7) (:add 16 8) (:add 17 9)))

(define-regression threads.tables.like-a-hash-table.nothing
  threads.tables.like-a-hash-table ((:add 0 0) (:add 0 1) (:set 0 2) (:remove 2) (:add 0 3)))

(define-regression threads.tables.entries-stay-found.pin-1
  threads.tables.entries-stay-found 2 2)

(define-regression threads.shared.mapping-changes-are-seen.chain
  threads.shared.mapping-changes-are-seen ((1 4) (4 5) (4 0)))

(define-regression threads.shared.mapping-changes-win.set
  threads.shared.mapping-changes-win :set)

(define-regression threads.shared.mapping-changes-win.remove
  threads.shared.mapping-changes-win :remove)

(define-regression threads.shared.font-changes-are-seen.pin-1
  threads.shared.font-changes-are-seen)

(define-regression threads.layout.nothing-asked-is-lost.old-division
  threads.layout.nothing-asked-is-lost ((left 80 left :allocate right 70 :worker)) nil)

(define-regression threads.layout.nothing-asked-is-lost.old-requirement
  threads.layout.nothing-asked-is-lost ((left 80 left :compose left 70 :worker)) nil)

(define-regression threads.layout.nothing-asked-is-lost.own-size
  threads.layout.nothing-asked-is-lost ((left 80 left :compose left 70 :worker)) t)

(define-regression threads.layout.nothing-asked-is-lost.while-the-size-is-computed
  threads.layout.nothing-asked-is-lost ((right 0 right :compose left 0 :same)) t)

(define-regression threads.layout.nothing-asked-is-lost.within-itself
  threads.layout.nothing-asked-is-lost ((left 80 left :allocate right 70 :same)) nil)

(define-regression threads.layout.nothing-asked-is-lost.after-a-throw
  threads.layout.nothing-asked-is-lost
  ((left 80 left :allocate right 70 :throw) (left 20 right :allocate right 30 :worker)) nil)

(define-regression threads.layout.ends-if-each-asks-for-another.always
  threads.layout.ends-if-each-asks-for-another 40)

(define-regression threads.layout.ends-if-each-asks-for-another.a-few
  threads.layout.ends-if-each-asks-for-another 3)

(define-regression threads.layout.who-leaves-a-note-reads-the-old-size.pin-1
  threads.layout.who-leaves-a-note-reads-the-old-size)

(define-regression threads.streams.each-process-sees-its-own-state.pin-1
  threads.streams.each-process-sees-its-own-state (((nil nil)) ((nil t)) ((t nil) (nil nil))))

(define-regression threads.streams.ended-processes-are-forgotten.pin-1
  threads.streams.ended-processes-are-forgotten 3)
