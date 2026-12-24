(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.stream-options
  :in :mcclim.ledger)

(define-application-frame stream-options-frame ()
  ()
  (:menu-bar nil)
  (:panes (plain :application :scroll-bars nil)
          (margin :application :scroll-bars nil :text-margin 200)
          (undrawn :application :scroll-bars nil :draw nil)
          (unrecorded :application :scroll-bars nil :record nil))
  (:layouts (default (vertically () plain margin undrawn unrecorded))))

(test ledger.pane-text-margin
  "A pane takes its text margin from :TEXT-MARGIN, as on Genera."
  (with-ledger-frame (frame 'stream-options-frame :width 600 :height 500)
    (let ((plain (find-pane-named frame 'plain)))
      (is (< 500 (stream-text-margin plain)))
      (is (= 200 (stream-text-margin (find-pane-named frame 'margin)))))))

(test ledger.text-margin-reset
  "Setting the margin to NIL restores the default margin, as on Genera."
  (with-ledger-frame (frame 'stream-options-frame :width 600 :height 500)
    (let* ((pane (find-pane-named frame 'plain))
           (default (stream-text-margin pane)))
      (setf (stream-text-margin pane) 200)
      (is (= 200 (stream-text-margin pane)))
      (setf (stream-text-margin pane) nil)
      (is (= default (stream-text-margin pane))))))

(test ledger.pane-draw-and-record
  "The options :DRAW and :RECORD hold in every process that uses the pane."
  (with-ledger-frame (frame 'stream-options-frame)
    (flet ((state (name)
             (let ((pane (find-pane-named frame name)))
               (list (and (stream-drawing-p pane) t)
                     (and (stream-recording-p pane) t)))))
      (loop for (name draw record) in '((plain t t) (undrawn nil t) (unrecorded t nil))
            do (is (equal (list draw record) (state name)))
               (is (equal (list draw record)
                          (bt:join-thread (let ((name name))
                                            (bt:make-thread (lambda () (state name)))))))))
    (flet ((count-after-drawing (name)
             (let ((pane (find-pane-named frame name)))
               (draw-rectangle* pane 0 0 20 20)
               (output-record-count (stream-output-history pane)))))
      (is (= 1 (count-after-drawing 'undrawn)))
      (is (= 0 (count-after-drawing 'unrecorded))))))
