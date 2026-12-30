(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.motion-translators
  :in :mcclim.ledger)

(define-presentation-type moved-over ())
(define-presentation-type clicked-on ())
(define-presentation-type touched ())
(define-presentation-type motion-result ())

(define-gesture-name ledger-motion :pointer-motion (t t))
(define-gesture-name ledger-release :pointer-button-release (:left))
(define-gesture-name ledger-button :pointer-button (:middle))

(defvar *focused-panes* '())

(defclass focused-interactor (interactor-pane) ())

(defmethod stream-set-input-focus :before ((stream focused-interactor))
  (push stream *focused-panes*))

(define-application-frame motion-frame ()
  ()
  (:menu-bar nil)
  (:panes (target :application :width 200 :height 100 :scroll-bars nil)
          (commands (make-pane 'focused-interactor :width 200 :height 100)))
  (:layouts (default (vertically () target commands))))

(define-presentation-translator move-over-it
    (moved-over motion-result motion-frame :gesture ledger-motion)
    (object)
  (list :motion object))

(define-presentation-translator release-it
    (moved-over motion-result motion-frame :gesture ledger-release)
    (object)
  (list :release object))

(define-presentation-translator click-it
    (clicked-on motion-result motion-frame :gesture ledger-button)
    (object)
  (list :button object))

(define-presentation-translator do-anything-to-it
    (touched motion-result motion-frame :gesture t)
    (object)
  (list :any object))

(defun pointer-result (type class &rest initargs)
  "What the translators make of an event of CLASS over a presentation of TYPE."
  (with-ledger-frame (frame 'motion-frame)
    (let ((pane (find-pane-named frame 'target)))
      (present-box 'box type pane)
      (apply #'queue-pointer pane class 10 10 initargs)
      (with-input-context ('motion-result) (object)
          (progn (read-gesture :stream pane :timeout 1)
                 :nothing)
        (motion-result object)))))

(test ledger.motion-translators
  "Translators run for a motion or a release if their gesture is of this very type."
  (let ((left (list :button +pointer-left-button+))
        (middle (list :button +pointer-middle-button+)))
    (is (equal '(:motion box) (pointer-result 'moved-over 'pointer-motion-event)))
    (is (equal '(:release box)
               (apply #'pointer-result 'moved-over 'pointer-button-release-event left)))
    (is (eq :nothing (apply #'pointer-result 'moved-over 'pointer-button-release-event middle)))
    (is (eq :nothing (apply #'pointer-result 'moved-over 'pointer-button-press-event left)))
    (is (equal '(:button box)
               (apply #'pointer-result 'clicked-on 'pointer-button-press-event middle)))
    (is (eq :nothing (apply #'pointer-result 'clicked-on 'pointer-button-release-event middle)))
    (is (equal '(:any box)
               (apply #'pointer-result 'touched 'pointer-button-press-event left)))
    (is (eq :nothing (pointer-result 'touched 'pointer-motion-event)))
    (is (eq :nothing (apply #'pointer-result 'touched
                            'pointer-button-release-event left)))))

(test ledger.motion-translators.focus
  "A click into an interactor gives it the keyboard focus, a motion does not."
  (with-ledger-frame (frame 'motion-frame)
    (let ((commands (find-pane-named frame 'commands)))
      (flet ((focused-p (class &rest initargs)
               (let ((*focused-panes* '()))
                 (climi::input-context-button-press-handler
                  commands (apply #'make-instance class :sheet commands
                                  :pointer (port-pointer (port commands))
                                  :x 5 :y 5 initargs))
                 (equal (list commands) *focused-panes*))))
        (is (not (focused-p 'pointer-motion-event)))
        (is (not (focused-p 'pointer-button-release-event :button +pointer-left-button+)))
        (is (focused-p 'pointer-button-press-event :button +pointer-left-button+))))))

(defun unread-pointer-events (pane)
  (loop for (class . initargs) in `((pointer-enter-event)
                                    (pointer-motion-event)
                                    (pointer-button-release-event :button ,+pointer-left-button+)
                                    (pointer-exit-event))
        collect (apply #'make-instance class :sheet pane :pointer (port-pointer (port pane))
                                             :x 5 :y 5 :modifier-state 0 initargs)))

(test ledger.read-gesture.pointer-events
  "READ-GESTURE returns a press and characters, but no motion, enter, exit or release."
  (with-ledger-frame (frame 'motion-frame)
    (let ((pane (find-pane-named frame 'target))
          (press (list 'pointer-button-press-event 10 10 :button +pointer-left-button+)))
      (flet ((append-events ()
               (dolist (event (unread-pointer-events pane))
                 (climi::stream-append-gesture pane event))))
        (append-events)
        (is (null (stream-listen pane)))
        (append-events)
        (is (null (read-gesture :stream pane :peek-p t :timeout 0)))
        (append-events)
        (is (equal '(nil :timeout)
                   (multiple-value-list (read-gesture :stream pane :timeout 0))))
        (append-events)
        (climi::stream-append-gesture pane #\a)
        (is (eql #\a (read-gesture :stream pane :peek-p t)))
        (is (stream-listen pane))
        (is (eql #\a (read-gesture :stream pane :timeout 0)))
        (append-events)
        (apply #'queue-pointer pane press)
        (is (typep (read-gesture :stream pane :timeout 1) 'pointer-button-press-event))
        (dolist (event (unread-pointer-events pane))
          (queue-event pane event)
          (is (eq event (event-read pane))))))))

(test ledger.read-gesture.timeout
  "Motions do not prolong the timeout, also when the input wait test is always true."
  (with-ledger-frame (frame 'motion-frame)
    (let ((pane (find-pane-named frame 'target)))
      (dolist (wait-test (list nil (constantly t)))
        (let* ((moving t)
               (mover (start-own-process
                       (lambda ()
                         (loop repeat 60
                               while moving
                               do (queue-pointer pane 'pointer-motion-event 10 10)
                                  (sleep 1/20)))))
               (reader (start-own-process
                        (lambda ()
                          (multiple-value-list
                           (read-gesture :stream pane :timeout 1/2
                                         :input-wait-test wait-test))))))
          (is (equal '(nil :timeout)
                     (join-own-process reader :timeout 2 :default :still-waiting)))
          (setf moving nil)
          (join-own-process mover :timeout 5))))))

(test ledger.read-gesture.wait-handler
  "The input wait test finds a motion in the buffer, and then the handler runs."
  (with-ledger-frame (frame 'motion-frame)
    (let ((pane (find-pane-named frame 'target)) (found '()) (handled 0))
      (loop while (event-read-no-hang pane))
      (queue-pointer pane 'pointer-motion-event 10 10)
      (is (null (read-gesture :stream pane :timeout 1/5
                              :input-wait-test (lambda (stream)
                                                 (let ((gesture (climi::stream-gesture-available-p
                                                                 stream)))
                                                   (when gesture
                                                     (push (type-of gesture) found))))
                              :input-wait-handler (lambda (stream)
                                                    (declare (ignore stream))
                                                    (incf handled)))))
      (is (equal '(pointer-motion-event) found))
      (is (= 1 handled)))))

(defun queue-key (pane name &optional character)
  (queue-event pane (make-instance 'key-press-event :sheet pane :modifier-state 0
                                                    :key-name name :key-character character)))

(defun read-with-pointer (pane &rest events)
  "What ACCEPT reads after \"alpha\", EVENTS, a paste at the start and the return key, and the
primary selection then."
  (loop for character across "alpha"
        do (queue-key pane (intern (string (char-upcase character)) :keyword) character))
  (loop for (class . arguments) in events
        do (apply #'queue-pointer pane class arguments))
  (queue-key pane :left)
  (queue-pointer pane 'pointer-button-press-event 0 5 :button +pointer-middle-button+)
  (queue-key pane :return #\Return)
  (list (join-own-process (start-own-process
                           (lambda () (accept 'string :stream pane :prompt nil)))
                          :timeout 20 :default :still-waiting)
        (clime:request-selection pane :primary 'string)))

(test ledger.input-line.drag
  "A drag in the input line marks text from the press to the release, wherever that is. One that
began with something else marks nothing."
  (let* ((left +pointer-left-button+)
         (drag `((pointer-motion-event 190 5 :button-state ,left)
                 (pointer-button-release-event 900 900 :button ,left :button-state ,left))))
    (with-ledger-frame (frame 'motion-frame)
      (is (equal '("alphaalpha" "alpha")
                 (apply #'read-with-pointer (find-pane-named frame 'commands)
                        `(pointer-button-press-event 0 5 :button ,left) drag))))
    (with-ledger-frame (frame 'motion-frame)
      (is (equal '("alpha" nil)
                 (apply #'read-with-pointer (find-pane-named frame 'commands)
                        `(pointer-motion-event 0 5 :button-state ,left) (rest drag)))))))
