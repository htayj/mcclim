(cl:in-package #:clim-properties)

(define-backend-property backend.graft.found-again
    ((requests (list (tuple (gen-member :default :graphics)
                            (gen-member :device :inches :millimeters)))))
    (:needs (:graft))
  (with-backend-port (port)
    (let ((grafts (make-hash-table :test 'equal)))
      (loop for (orientation units) in (cons '(:default :device) requests)
            for graft = (find-graft :port port :orientation orientation :units units)
            for known = (gethash (list orientation units) grafts)
            do (holds (eq (port graft) port))
               (holds (eq (graft-orientation graft) orientation))
               (holds (eq (graft-units graft) units))
               (when known
                 (classify :found)
                 (holds (eq graft known)))
               (setf (gethash (list orientation units) grafts) graft))
      (let ((listed '()))
        (map-over-grafts (lambda (graft) (push graft listed)) port)
        (holds (alexandria:set-equal listed (alexandria:hash-table-values grafts)))
        (holds (= (length listed) (hash-table-count grafts)))))))

(defun backend-graft-size (graft direction units)
  (ecase direction
    (:horizontal (graft-width graft :units units))
    (:vertical (graft-height graft :units units))))

(define-backend-property backend.graft.region-is-its-size
    ((times (gen-integer-in 0 1)))
    (:needs (:graft))
  (with-backend-port (port)
    (loop repeat (1+ times)
          for graft = (find-graft :port port)
          do (holds (every #'=
                           (multiple-value-list (bounding-rectangle* (sheet-region graft)))
                           (list 0 0
                                 (backend-graft-size graft :horizontal :device)
                                 (backend-graft-size graft :vertical :device)))))))

(define-backend-property backend.graft.units-agree
    ((direction (gen-member :horizontal :vertical)))
    (:needs (:graft))
  (with-backend-port (port)
    (let ((graft (find-graft :port port)))
      (flet ((size (units) (backend-graft-size graft direction units)))
        (dolist (units '(:device :inches :millimeters))
          (holds (typep (size units) '(real (0))) "in ~S" units))
        (holds (<= (abs (- (* 254/10 (size :inches)) (size :millimeters))) 1/2))))))

(define-backend-property backend.graft.screen-is-one
    ((direction (gen-member :horizontal :vertical)))
    (:needs (:graft))
  (with-backend-port (port)
    (holds (= 1 (backend-graft-size (find-graft :port port) direction :screen-sized)))))
