;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2022 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Windowing protocol (with extensions).
;;;
(in-package "CLIM-INTERNALS")

;;; Windowing Substrate

;;; 7 Properties of Sheets

;;; 7.1 Basic Sheet Classes

(pledge :class basic-sheet (sheet))
(defgeneric sheet-name (instance))
(define-accessor sheet-pretty-name (new-value instance))
(define-accessor sheet-icon (new-value instance))
(define-accessor sheet-pointer-cursor (new-value instance))
(define-accessor sheet-grabbed-pointer-cursor (new-value instance))

;;; 7.2 Relationships Between Classes

;;; 7.2.1 Sheet Relationship Functions
(defgeneric sheet-parent (instance))
(defgeneric sheet-children (instance))
(defgeneric sheet-child (instance))
(defgeneric sheet-adopt-child (sheet child))
(define-keyword-generic sheet-disown-child (sheet child &key errorp))
(defgeneric sheet-siblings (sheet))
(defgeneric sheet-enabled-children (sheet))
(defgeneric sheet-ancestor-p (sheet putative-ancestor))
(defgeneric raise-sheet (sheet))
(defgeneric bury-sheet (sheet))
(defgeneric reorder-sheets (sheet new-ordering))
(defgeneric shrink-sheet (sheet))
(pledge :condition sheet-is-not-child (error))
(pledge :condition sheet-is-top-level (error))
(pledge :condition sheet-is-not-top-level (error))
(pledge :condition sheet-ordering-underspecified (error))
(pledge :condition sheet-is-not-ancestor (error))
(pledge :condition sheet-already-has-parent (error))
(pledge :condition sheet-supports-only-one-child (error))
(define-accessor sheet-enabled-p (new-value instance))
(defgeneric sheet-viewable-p (sheet))
(defgeneric sheet-occluding-sheets (sheet child))
(defgeneric map-over-sheets (fun sheet))

;;; 7.2.2 Sheet Genealogy Classes
(pledge :mixin sheet-parent-mixin)
(pledge :mixin sheet-leaf-mixin)
(pledge :mixin sheet-single-child-mixin)
(pledge :mixin sheet-multiple-child-mixin)
(pledge :mixin sheet-permanently-enabled-mixin)

;;; 7.3 Sheet Geometry

;;; 7.3.1 Sheet Geometry Functions
(define-accessor sheet-transformation (new-value instance))
(define-accessor sheet-region (new-value instance))
(defgeneric move-sheet (sheet x y))
(defgeneric resize-sheet (sheet width height))
(defgeneric move-and-resize-sheet (sheet x y width height))
(defgeneric map-sheet-position-to-parent (sheet x y))
(defgeneric map-sheet-position-to-child (sheet x y))
(defgeneric map-sheet-rectangle*-to-parent (sheet x1 y1 x2 y2))
(defgeneric map-sheet-rectangle*-to-child (sheet x1 y1 x2 y2))
(defgeneric map-over-sheets-containing-position (fun sheet x y))
(defgeneric map-over-sheets-overlapping-region (fun sheet region))
(defgeneric child-containing-position (sheet x y))
(defgeneric children-overlapping-region (sheet region))
(defgeneric children-overlapping-rectangle* (sheet x1 y1 x2 y2))
(defgeneric sheet-delta-transformation (sheet ancestor))
(defgeneric sheet-allocated-region (sheet child))

;;; 7.3.1 Sheet Geometry Classes
(pledge :mixin sheet-identity-transformation-mixin)
(pledge :mixin sheet-translation-mixin)
(pledge :mixin sheet-y-inverting-transformation-mixin)
(pledge :mixin sheet-transformation-mixin)

;;; 8 Sheet Protocols

;;; 8.1 Input Protocol

;;; 8.1.1 Input Protocol Functions
(defgeneric sheet-event-queue (sheet))
(define-keyword-generic process-next-event (port &key wait-function timeout))
(define-accessor port-keyboard-input-focus (new-value instance))
(defgeneric note-input-focus-changed (sheet state)
  (:documentation "Called when a sheet receives or loses the keyboard input
focus. STATE argument is T when the sheet gains focus and NIL otherwise. This
is a McCLIM extension."))
(defgeneric note-sheet-gain-focus (sheet)
  (:documentation "Called after SHEET has received the keyboard input focus, in the process that
sets the focus.")
  (:method (sheet)
    (declare (ignore sheet))))
(defgeneric note-sheet-lose-focus (sheet)
  (:documentation "Called after SHEET has lost the keyboard input focus, in the process that
sets the focus.")
  (:method (sheet)
    (declare (ignore sheet))))
(defgeneric distribute-event (port event))
(defgeneric dispatch-event (client event))
(defgeneric queue-event (client event))
(defgeneric schedule-event (client event delay))
(defgeneric handle-event (client event))
(defgeneric event-read (client))
(defgeneric event-read-no-hang (client))
(defgeneric event-peek (client &optional event-type))
(defgeneric event-unread (client event))
(defgeneric event-listen (client))
(define-keyword-generic event-read-with-timeout (client &key timeout wait-function) (:documentation "Reads event from the event queue. Function returns when event is succesfully
read, timeout expires or wait-function returns true. Time of wait-function call
depends on a port."))
(define-keyword-generic event-listen-or-wait (client &key timeout wait-function) (:documentation "When wait-function is nil then function waits for available event. Otherwise
function returns when wait-function predicate yields true. Time of wait-function
call depends on a port."))

(define-protocol-class queue nil)
(define-accessor queue-port (new-value instance))
(define-accessor queue-head (new-value instance))
(define-accessor queue-tail (new-value instance))
(pledge :class simple-queue (event-queue))
(pledge :class concurrent-queue (event-queue))

(defgeneric queue-read (queue)
  (:documentation "Reads one item from the queue (blocking)."))

(defgeneric queue-drain (queue)
  (:documentation "Reads all elements from the queue and empties it."))

(defgeneric queue-read-no-hang (queue)
  (:documentation "Reads one item from the queue. If queue is empty returns NIL."))

(defgeneric queue-read-or-wait (queue timeout wait-function)
  (:documentation "Waits until wait-function returns true, queue
is not empty or none of the above happened before a timeout.

- Returns (values nil :wait-function) if wait-function returns true
- Reads and returns one item from the queue if it is not empty
- Returns (values nil :timeout) otherwise."))

(defgeneric queue-schedule (queue item delay)
  (:documentation "Append the item at the end of the queue after DELAY seconds."))

(defgeneric queue-append (queue item)
  (:documentation "Append the item at the end of the queue. Does item compression."))

(defgeneric queue-prepend (queue item)
  (:documentation "Prepend the item to the beginning of the queue."))

(defgeneric queue-peek (queue)
  (:documentation "Peeks the first item in a queue. Queue is left unchanged.
If queue is empty returns NIL."))

(defgeneric queue-peek-if (predicate queue)
  (:documentation "Goes through the whole queue and returns the first item,
which satisfies PREDICATE. Queue is left unchanged. Returns NIL if there is no
such item."))

(defgeneric queue-peek-discarding (predicate queue)
  (:documentation "Removes items from the front of the queue until the first one
satisfies PREDICATE. Returns that item, which stays in the queue, or NIL if there
is no such item."))

(defgeneric queue-listen (queue)
  (:documentation "Returns true if there are any items in the queue. Otherwise
returns NIL."))

(defgeneric queue-listen-or-wait (queue timeout wait-function)
  (:documentation "Waits until wait-function returns true, queue
is not empty or none of the above happened before a timeout.

- Returns (values nil :wait-function) when wait-function returns true
- Returns true when there are items in the queue before a timeout
- Returns (values nil :timeout) otherwise."))

;;; 8.1.2 Input Protocol Classes
(pledge :mixin standard-sheet-input-mixin)
(pledge :mixin immediate-sheet-input-mixin)
(pledge :mixin sheet-mute-input-mixin)
(pledge :mixin delegate-sheet-input-mixin)
(define-accessor delegate-sheet-delegate (new-value instance))

;;; 8.2 Standard Device Events
(define-protocol-class event nil nil (:default-initargs :timestamp nil))
(pledge :macro define-event-class (name superclasses slots &rest options))
(defgeneric event-timestamp (instance))
(defgeneric event-type (instance))
(pledge :class device-event (event) nil (:default-initargs :sheet nil :modifier-state nil))
(defgeneric device-event-x (instance))
(defgeneric device-event-y (instance))
(defgeneric device-event-native-x (instance))
(defgeneric device-event-native-y (instance))
(defgeneric event-sheet (instance))
(defgeneric event-modifier-state (instance))
(pledge :class keyboard-event (device-event) nil (:default-initargs :key-name nil))
(defgeneric keyboard-event-key-name (instance))
(defgeneric keyboard-event-character (instance))
(defgeneric keyboard-event-repeat-p (instance))
(pledge :class key-press-event (keyboard-event))
(pledge :class key-release-event (keyboard-event))
(pledge :class pointer-event (device-event) nil (:default-initargs :pointer nil :x nil :y nil))
(defgeneric pointer-event-x (instance))
(defgeneric pointer-event-y (instance))
(defgeneric pointer-event-native-x (instance))
(defgeneric pointer-event-native-y (instance))
(defgeneric pointer-event-pointer (instance))
(pledge :class pointer-button-event (pointer-event))
(defgeneric pointer-event-button (instance))
(pledge :class pointer-button-press-event (pointer-button-event))
(pledge :class pointer-button-release-event (pointer-button-event))
(pledge :class pointer-button-hold-event (pointer-button-event))
(pledge :class pointer-click-event (pointer-button-event))
(pledge :class pointer-double-click-event (pointer-button-event))
(pledge :class pointer-click-and-hold-event (pointer-button-event))
(pledge :class pointer-scroll-event (pointer-button-event))
(defgeneric pointer-event-delta-x (instance))
(defgeneric pointer-event-delta-y (instance))
(pledge :class pointer-motion-event (pointer-event))
(pledge :class pointer-boundary-event (pointer-motion-event))
(defgeneric synthesize-pointer-motion-event (port pointer &optional sheet)
  (:documentation "Create a CLIM pointer motion event based on the current pointer state."))
(declfun synthesize-boundary-events (port event))
(defgeneric pointer-boundary-event-kind (pointer-boundary-event))

(defgeneric pointer-update-state (pointer event)
  (:documentation "Called by port event dispatching code to update the modifier
and button states of the pointer."))

(pledge :class pointer-enter-event (pointer-boundary-event))
(pledge :class pointer-exit-event (pointer-boundary-event))
(pledge :class pointer-grab-enter-event (pointer-enter-event))
(pledge :class pointer-grab-leave-event (pointer-exit-event))
(pledge :class pointer-ungrab-enter-event (pointer-enter-event))
(pledge :class pointer-ungrab-leave-event (pointer-exit-event))
(pledge :class window-event (event) nil (:default-initargs :region))
(defgeneric window-event-region (instance))
(defgeneric window-event-native-region (instance))
(defgeneric window-event-mirrored-sheet (instance))
(pledge :class window-configuration-event (window-event))
(pledge :class window-repaint-event (window-event))
(pledge :class window-map-event (window-event))
(pledge :class window-unmap-event (window-event))
(pledge :class window-destroy-event (window-event))
(pledge :class window-manager-event (window-event) nil (:default-initargs :sheet))
(pledge :class window-manager-delete-event (window-manager-event))
(pledge :class window-manager-focus-event (window-manager-event))
(pledge :class window-manager-unfocus-event (window-manager-event))
(pledge :class window-manager-iconify-event (window-manager-event))
(pledge :class window-manager-deiconify-event (window-manager-event))
(pledge :class timer-event (event))
(pledge :class lambda-event (event))
(defgeneric lambda-event-thunk (instance))
(pledge :macro with-synchronization (sheet test &body body))
(pledge :constant +pointer-left-button+ fixnum)
(pledge :constant +pointer-middle-button+ fixnum)
(pledge :constant +pointer-right-button+ fixnum)
(pledge :constant +pointer-wheel-up+ fixnum)
(pledge :constant +pointer-wheel-down+ fixnum)
(pledge :constant +pointer-wheel-left+ fixnum)
(pledge :constant +pointer-wheel-right+ fixnum)
(pledge :constant +shift-key+ fixnum)
(pledge :constant +control-key+ fixnum)
(pledge :constant +meta-key+ fixnum)
(pledge :constant +super-key+ fixnum)
(pledge :constant +hyper-key+ fixnum)
(pledge :constant +alt-key+ fixnum)

;;; 8.3 Output Protocol

;;; 8.3.3 Output Protocol Functions
(pledge :mixin standard-sheet-output-mixin)
(pledge :mixin sheet-mute-output-mixin)
(pledge :mixin sheet-with-medium-mixin)
(pledge :mixin permanent-medium-sheet-output-mixin)
(pledge :mixin temporary-medium-sheet-output-mixin)

;;; 8.3.4 Associating a Medium with a Sheet
(pledge :macro with-sheet-medium ((medium sheet) &body body))
(pledge :macro with-sheet-medium-bound ((medium sheet) &body body))
(defgeneric invoke-with-sheet-medium (cont sheet))
(defgeneric sheet-medium-port (sheet)
  (:documentation "The port that makes a medium for output to SHEET, or NIL if SHEET takes none.")
  (:method (sheet)
    (port sheet)))
(defgeneric invoke-with-sheet-medium-bound (cont medium sheet))
(defgeneric sheet-medium (instance))

;;; 8.4 Repaint Protocol

;;; 8.4.1 Repaint Protocol Functions
(defgeneric dispatch-repaint (sheet region))
(defgeneric queue-repaint (sheet region))
(defgeneric handle-repaint (sheet region))
(defgeneric repaint-sheet (sheet region))

;;; 8.4.2 Repaint Protocol Classes
(pledge :mixin standard-repainting-mixin)
(pledge :mixin immediate-repainting-mixin)
(pledge :mixin sheet-mute-repainting-mixin)
(pledge :mixin always-repaint-background-mixin)
(pledge :mixin never-repaint-background-mixin)

;;; 8.5 Sheet Notification Protocol

;;; 8.5.1 Relationship to Window System Change Notifications
(defgeneric note-sheet-grafted (sheet))
(defgeneric note-sheet-degrafted (sheet))
(defgeneric note-sheet-adopted (sheet))
(defgeneric note-sheet-disowned (sheet))
(defgeneric note-sheet-enabled (sheet))
(defgeneric note-sheet-disabled (sheet))

(defgeneric note-sheet-grafted-internal (port sheet))
(defgeneric note-sheet-degrafted-internal (port sheet))

;;; 8.5.2 Sheet Geometry Notifications
(define-keyword-generic note-sheet-region-changed (sheet &key port-did-it)
  (:documentation "PORT-DID-IT is true when the change follows one of the mirror."))
(define-keyword-generic note-sheet-transformation-changed (sheet &key port-did-it)
  (:documentation "PORT-DID-IT is true when the change follows one of the mirror."))

;;; 9 Ports, Grafts and Mirrored Sheets

;;; 9.2 Ports

(pledge :class basic-port)
(declfun find-port (&key (server-path *default-server-path*) &allow-other-keys))
(defgeneric find-port-type (symbol))
(pledge :variable *default-server-path*)
(pledge :macro with-port ((port-var server &rest args &key &allow-other-keys) &body body))
(declfun invoke-with-port (continuation server &rest args &key &allow-other-keys))
(pledge :macro with-port-locked ((port) &body body))
(defgeneric invoke-with-port-locked (port continuation))
(declfun map-over-ports (fun))
(defgeneric port-server-path (instance))
(defgeneric port-name (instance))
(defgeneric port-type (instance))
(defgeneric port-modifier-state (instance))
(defgeneric port-properties (port &optional indicator))
(defgeneric (setf port-properties) (property port &optional indicator))
(defgeneric restart-port (port))
(defgeneric destroy-port (port))
(define-accessor port-grafts (new-value instance))
(define-accessor port-event-process (new-value instance))
(define-accessor port-lock (new-value instance))
(defgeneric port-text-style-mappings (instance))
(define-accessor port-pointer (new-value instance))
(defgeneric port-cursors (instance))
(defgeneric port-selections (instance))
(define-accessor port-grabbed-sheet (new-value instance))
(define-accessor port-pressed-sheet (new-value instance))
(declfun stored-object (port selection))
(declfun remove-stored-object (port selection))

;;; McCLIM extension: Font listing
(defgeneric port-all-font-families (port &key invalidate-cache &allow-other-keys)
  (:documentation "Returns the list of all FONT-FAMILY instances known by PORT.
With INVALIDATE-CACHE, cached font family information is discarded, if any."))

(defgeneric font-family-name (font-family)
  (:documentation "Return the font family's name.  This name is meant for user display,
and does not, at the time of this writing, necessarily the same string
used as the text style family for this port."))

(defgeneric font-family-port (font-family)
  (:documentation "Return the port this font family belongs to."))

(defgeneric font-family-all-faces (font-family)
  (:documentation "Return the list of all font-face instances for this family."))

(defgeneric font-face-name (font-face)
  (:documentation "Return the font face's name.  This name is meant for user display,
and does not, at the time of this writing, necessarily the same string
used as the text style face for this port."))

(defgeneric font-face-family (font-face)
  (:documentation "Return the font family this face belongs to."))

(defgeneric font-face-all-sizes (font-face)
  (:documentation "Return the list of all font sizes known to be valid for this font,
if the font is restricted to particular sizes.  For scalable fonts, arbitrary
sizes will work, and this list represents only a subset of the valid sizes.
See font-face-scalable-p."))

(defgeneric font-face-scalable-p (font-face)
  (:documentation "Return true if this font is scalable, as opposed to a bitmap font.  For
a scalable font, arbitrary font sizes are expected to work."))

(defgeneric font-face-text-style (font-face &optional size)
  (:documentation "Return an extended text style describing this font face in the specified
size.  If size is nil, the resulting text style does not specify a size."))

(pledge :class font-family)
(pledge :class font-face)
(pledge :class basic-font-family)
(pledge :class basic-font-face)

;;; 9.3 Grafts
(pledge :class graft nil)
(declfun graftp (graft))
(define-keyword-generic make-graft (port &key orientation units))
(defgeneric sheet-grafted-p (sheet))
(declfun find-graft (&key (port nil) (server-path *default-server-path*) (orientation :default) (units :device)))
(defgeneric map-over-grafts (fun port))
(pledge :macro with-graft-locked ((graft) &body body))
(defgeneric graft-orientation (instance))
(defgeneric graft-units (instance))
(define-keyword-generic graft-width (graft &key units))
(define-keyword-generic graft-height (graft &key units))
(declfun graft-pixels-per-millimeter (graft &key orientation))
(declfun graft-pixels-per-inch (graft &key orientation))
(defgeneric graft-pixel-aspect-ratio (graft))

;;; 9.4 Mirrors and Mirrored Sheets
(pledge :mixin mirrored-sheet-mixin)
(pledge :mixin top-level-sheet-mixin)
(pledge :mixin unmanaged-sheet-mixin)
(declfun get-top-level-sheet (sheet))

;;; 9.4.1 Mirror Functions
(defgeneric sheet-direct-mirror (sheet))
(defgeneric sheet-mirrored-ancestor (sheet))
(defgeneric sheet-mirror (sheet))
(defgeneric realize-mirror (port mirrored-sheet))
(defgeneric destroy-mirror (port mirrored-sheet))
(defgeneric raise-mirror (port sheet))
(defgeneric bury-mirror (port sheet))
(defgeneric set-mirror-name (port sheet name))
(defgeneric set-mirror-icon (port sheet icon))
(defgeneric set-mirror-geometry (port sheet region))
(defgeneric put-mirror-geometry (port sheet region))
(defgeneric move-mirror-pixels (port sheet x1 y1 x2 y2 dx dy)
  (:documentation "Copy the pixels from column X1 and row Y1 below X2 and Y2 of the mirror of
SHEET by DX and DY. Return false, and change nothing, if that is not possible.")
  (:method (port sheet x1 y1 x2 y2 dx dy)
    (declare (ignore port sheet x1 y1 x2 y2 dx dy))
    nil))
(defgeneric enable-mirror (port sheet))
(defgeneric disable-mirror (port sheet))
(defgeneric shrink-mirror (port sheet))
(defgeneric unshrink-mirror (port sheet))
(defgeneric note-size-limits-changed (port sheet)
  (:documentation "Called after the top-level SHEET was laid out. The user may now be able to make
its window smaller or larger than before.")
  (:method (port sheet)
    (declare (ignore port sheet))
    nil))
(defgeneric note-window-shown (port sheet)
  (:documentation "Called when the window of the top-level SHEET has appeared. From now on its place
is that of its inside, also for a window manager that puts a frame around it. Before, a place is that
of the whole window.")
  (:method (port sheet)
    (declare (ignore port sheet))
    nil))
(defconstant +place-of-inside+ (logior 10 (ash 1 8) (ash 1 9) (ash 1 12))
  "The first datum of the message _NET_MOVERESIZE_WINDOW from an application that gives X and Y with
the static gravity.")
(defgeneric window-frame-margins (port sheet)
  (:documentation "The width at the left and the height at the top of what a window manager has put
around the window of SHEET.")
  (:method (port sheet)
    (declare (ignore port sheet))
    (values 0 0)))
(define-accessor sheet-mirror-geometry (new-value instance))
(defgeneric update-mirror-geometry (sheet))
(defgeneric (setf %sheet-direct-mirror) (new-val sheet))

;;; 9.4.2 Internal Interfaces for Native Coordinates
(defgeneric sheet-native-transformation (instance))
(defgeneric sheet-native-region (instance))
(defgeneric sheet-native-region* (sheet)
  (:documentation "The edges of the region of a sheet with a mirror."))
(defgeneric sheet-device-transformation (instance))
(defgeneric sheet-device-region (instance))
(defgeneric invalidate-cached-transformations (sheet))
(defgeneric invalidate-cached-regions (sheet))

;;; 22.4 The Pointer Protocol
(define-protocol-class pointer nil)
(pledge :class standard-pointer)
(define-accessor pointer-sheet (new-value instance))
(defgeneric pointer-button-state (instance))
(define-accessor pointer-position (x y pointer)
  (:documentation "The position of POINTER in the sheet under it, or on the graft
if there is none. NIL if it is not on the screen of the port."))
(define-accessor pointer-screen-position (x y pointer)
  (:documentation "The position of POINTER in the native coordinates of the graft,
or NIL if it is not on that screen."))
(defgeneric pointer-set-position (pointer x y &optional port-did-it)
  (:documentation "The setter of POINTER-POSITION as a function. If PORT-DID-IT is
true the pointer is there already."))
(defgeneric pointer-native-position (pointer)
  (:documentation "The position in the window under POINTER, or on the screen if
there is none."))
(defgeneric pointer-set-native-position (pointer x y &optional port-did-it))
(define-accessor pointer-cursor (new-value pointer))
(pledge :macro with-pointer-grabbed ((sheet &rest options) &body body))
(defgeneric port-force-output (port)
  (:documentation "Flush the output buffer of PORT, if there is one."))
(define-keyword-generic port-grab-pointer (port pointer sheet &key multiple-window)
  (:documentation "Grab the specified pointer."))
(defgeneric port-ungrab-pointer (port pointer sheet)
  (:documentation "Ungrab the specified pointer."))
(defgeneric port-set-pointer-cursor (port pointer cursor)
  (:documentation "Show CURSOR in the window under POINTER until the pointer enters
a sheet with another cursor. The value of POINTER-CURSOR stays."))
(defgeneric set-sheet-pointer-cursor (port sheet cursor)
  (:documentation "Show CURSOR over SHEET, which has a mirror. CURSOR is one of
*POINTER-CURSOR-NAMES*, NIL for the usual one or, if the port can show it, a pattern. A port without
cursors does nothing."))
