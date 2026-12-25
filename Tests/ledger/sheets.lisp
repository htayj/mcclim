(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.sheets
  :in :mcclim.ledger)

(test ledger.sheet-child
  "The only child of any sheet; more than one is an error."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'scrolled)))
      (is (eq pane (clim:sheet-child (pane-viewport pane))))
      (is (null (clim:sheet-child pane))))
    (let ((parent (find-if (lambda (sheet) (rest (sheet-children sheet)))
                           (let ((sheets '()))
                             (map-over-sheets (lambda (sheet) (push sheet sheets))
                                              (frame-top-level-sheet frame))
                             sheets))))
      (is (not (null parent)))
      (signals climi::sheet-supports-only-one-child (clim:sheet-child parent)))))

(test ledger.sheet-native-region*
  "The edges of a sheet with a mirror. A sheet without one has no such region."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((top (frame-top-level-sheet frame)))
      (is (equalp '(0 0 300 400) (multiple-value-list (clim:sheet-native-region* top))))
      (is (equalp (edges (sheet-region (graft top)))
                  (multiple-value-list (clim:sheet-native-region* (graft top)))))
      (signals error (clim:sheet-native-region* (find-pane-named frame 'fixed))))))

(defclass disabled-sheet (basic-sheet) () (:default-initargs :enabled-p nil))
(defclass enabled-sheet (clim:sheet-permanently-enabled-mixin disabled-sheet) ())

(test ledger.sheet-permanently-enabled-mixin
  (is (not (sheet-enabled-p (make-instance 'disabled-sheet))))
  (is (sheet-enabled-p (make-instance 'enabled-sheet))))

(defclass point-graft (clim:standard-graft) ())
(defmethod graft-width ((graft point-graft) &key (units :device))
  (ecase units (:device 1440) (:inches 10)))
(defmethod graft-height ((graft point-graft) &key (units :device))
  (ecase units (:device 720) (:inches 10)))

(test ledger.standard-graft
  (let ((graft (make-instance 'point-graft)))
    (is (= 2 (clim:graft-pixels-per-point graft)))
    (is (= 1 (clim:graft-pixels-per-point graft :orientation :vertical)))
    (is (climi::graftp graft)))
  (is (eq 'graft (class-name (find-class 'clim:standard-graft))))
  (with-ledger-frame (frame 'stream-options-frame)
    (is (typep (graft (frame-top-level-sheet frame)) 'clim:standard-graft))))

(test ledger.pointer-click-hold-event
  (let ((event (make-instance 'clim:pointer-click-hold-event
                              :sheet nil :x 1 :y 2 :button +pointer-left-button+)))
    (is (eq :pointer-click-hold (event-type event)))
    (is (typep event 'pointer-click-event))))
