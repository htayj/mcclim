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
