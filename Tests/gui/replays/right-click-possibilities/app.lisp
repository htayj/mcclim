(in-package "CLIM-USER")

(define-application-frame right-click-possibilities () ()
  (:pane :interactor)
  (:geometry :width 500 :height 300))

(define-presentation-type fruit ())

(define-presentation-method accept ((type fruit) stream (view textual-view) &key)
  (values
   (completing-from-suggestions
       (stream :possibility-printer
               (lambda (possibility type stream)
                 (gui-log:note "POSSIBLE ~A" (first possibility))
                 (present possibility type :stream stream)))
     (suggest "apple" 1)
     (suggest "apricot" 2)
     (suggest "banana" 3))))

(define-right-click-possibilities-command (com-ask :name t) ()
  (gui-log:note "ASKING")
  (gui-log:note "TAKEN ~A" (accept 'fruit)))

(define-right-click-possibilities-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'right-click-possibilities))
(gui-log:note "STOPPED")
