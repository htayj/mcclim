;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2001 by Arnaud Rouanet <rouanet@emi.u-bordeaux.fr>
;;;  (c) Copyright 2001 by Lionel Salabartan <salabart@emi.u-bordeaux.fr>
;;;  (c) Copyright 2002 by Alexey Dejneka <adejneka@comail.ru>
;;;  (c) Copyright 2002 by Gilbert Baumann <unk6@rz.uni-karlsruhe.de>
;;;  (c) Copyright 2022 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;

;;; TODO:
;;;
;;; - do smth with POSTSCRIPT-GRAFT.

;;; Also missing IMO:
;;;
;;; - WITH-OUTPUT-TO-POSTSCRIPT-STREAM should offer a :PAPER-SIZE option.
;;; - NEW-PAGE should also offer to specify the page name.
;;; - device fonts are missing
;;; - font metrics are missing
;;;
;;;--GB

(in-package #:clim-postscript)

(defun device-font-postscript-name (text-style)
  (%font-name-postscript-name (clim-internals::device-font-name text-style)))

(defun write-font-to-postscript-stream (stream text-style)
  (with-open-file (font-stream
                   (clim-postscript-font:postscript-device-font-name-font-file
                    (clim-internals::device-font-name text-style))
                   :direction :input
                   :external-format :latin-1)
    (let ((font (make-string (file-length font-stream))))
      (read-sequence font font-stream)
      (format (sheet-mirror stream) "%%BeginResource: font ~A~%~A~&%%EndResource~%"
              (device-font-postscript-name text-style) font))))

(defmethod invoke-with-output-to-drawing-stream
    (continuation (port (eql :ps)) file-stream &rest args
     &key (device-type :a4) (orientation :portrait) &allow-other-keys)
  (flet ((make-it (file-stream)
           (with-port (port :ps :stream file-stream
                                :device-type device-type
                                :page-orientation orientation)
             (apply #'invoke-with-output-to-drawing-stream
                    continuation port file-stream args))))
    (typecase file-stream
      ((or pathname string)
       (with-open-file (stream file-stream :direction :output
                                           :if-does-not-exist :create
                                           :if-exists :supersede)
         (make-it stream)))
      (t (make-it file-stream)))))

(defmethod invoke-with-output-to-drawing-stream
    (continuation (port postscript-port) (file-stream stream)
     &key (device-type :a4) multi-page scale-to-fit (orientation :portrait) header-comments)
  (let ((stream (make-postscript-stream port device-type
                                        multi-page scale-to-fit
                                        orientation header-comments))
        (trim-page-to-output-size (eql device-type :eps))
        translate-x translate-y)
    (sheet-adopt-child (find-graft :port port) stream)
    (unwind-protect
         (with-slots (title for) stream
           (with-output-recording-options (stream :record t :draw nil)
             (with-graphics-state (stream)
               ;; we need at least one level of saving -- APD, 2002-02-11
               (funcall continuation stream)
               (if trim-page-to-output-size
                   (stream-close-text-output-record stream)
                   (new-page stream)))) ; Close final page.
           (format file-stream "%!PS-Adobe-3.0~@[ EPSF-3.0~*~]~@
                                           %%Creator: McCLIM~@
                                           %%Title: ~A~@
                                           %%For: ~A~@
                                           %%LanguageLevel: 2~%"
                   trim-page-to-output-size title for)
           (if trim-page-to-output-size
               (let ((record (stream-output-history stream)))
                 (with-bounding-rectangle* (lx ly ux uy) record
                   (setf translate-x (- (floor lx))
                         translate-y (ceiling uy))
                   (format file-stream "%%BoundingBox: ~A ~A ~A ~A~%"
                           0 0
                           (+ translate-x (ceiling ux))
                           (- translate-y (floor ly)))))
               (let ((width (graft-width (graft stream)))
                     (height (graft-height (graft stream)))
                     (paper (device-type port)))
                 (format file-stream "%%BoundingBox: 0 0 ~A ~A~@
                                               %%DocumentMedia: ~A ~A ~A 0 () ()~@
                                               %%Pages: (atend)~%"
                         width height
                         (if (listp paper) "Custom" paper)
                         width height)))
           (format file-stream "~@[%%DocumentSuppliedResources: ~{font ~A~%~^%%+ ~}~]"
                   (mapcar #'device-font-postscript-name (document-device-fonts stream)))
           (format file-stream "%%DocumentNeededResources: (atend)~@
                                           %%EndComments~%~%")
           (write-postscript-dictionary file-stream)
           (unless trim-page-to-output-size
             (format file-stream "%%BeginSetup~@
                                  << /PageSize [ ~A ~A ] >> setpagedevice~@
                                  %%EndSetup~%"
                     (graft-width (graft stream))
                     (graft-height (graft stream))))
           (dolist (text-style (document-device-fonts stream))
             (write-font-to-postscript-stream stream text-style))
           (start-page stream)
           (format file-stream "~@[~A ~]~@[~A translate~%~]" translate-x translate-y)

           (with-output-recording-options (stream :draw t :record nil)
             (with-graphics-state (stream)
               (if trim-page-to-output-size
                   (replay (stream-output-history stream) stream +everywhere+)
                   (let ((last-page (first (postscript-pages stream))))
                     (dolist (page (reverse (postscript-pages stream)))
                       (climi::letf (((sheet-transformation stream)
                                      (make-postscript-transformation
                                       (sheet-native-region (graft stream))
                                       page
                                       scale-to-fit)))
                         (replay page stream
                                 (if scale-to-fit
                                     +everywhere+
                                     (sheet-region stream))))
                       (unless (eql page last-page)
                         (emit-new-page stream))))))))

      (with-slots (current-page document-fonts) stream
        (format file-stream "end~%showpage~%~@
                                        %%Trailer~@
                                        %%Pages: ~D~@
                                        %%DocumentNeededResources: ~{font ~A~%~^%%+ ~}~@
                                        %%EOF~%"
                current-page (reverse document-fonts))
        (finish-output file-stream)))))

(defun start-page (stream)
  (with-slots (current-page) stream
    (let ((file-stream (sheet-mirror stream)))
      (format file-stream "%%Page: ~D ~:*~D~%" (incf current-page))
      (format file-stream "~A begin~%" *dictionary-name*))))

(defmethod new-page ((stream postscript-stream))
  (stream-close-text-output-record stream)
  (push (stream-output-history stream) (postscript-pages stream))
  (let ((history (make-instance 'standard-tree-output-history :stream stream)))
    (setf (slot-value stream 'climi::output-history) history
          (stream-current-output-record stream) history))
  (setf (stream-cursor-position stream)
        (stream-cursor-initial-position stream)))

(defun emit-new-page (stream)
  (postscript-restore-graphics-state stream)
  (format (sheet-mirror stream) "end~%showpage~%")
  (start-page stream)
  (postscript-save-graphics-state stream))

(defun document-device-fonts (stream)
  "A text style for each device font in the recorded output of STREAM. The fonts come before
the pages in the document, so they must be known before the output is replayed."
  (let ((text-styles '()))
    (labels ((visit (record)
               (when (typep record 'climi::gs-text-style-mixin)
                 (let ((text-style (climi::graphics-state-text-style record)))
                   (when (device-font-text-style-p text-style)
                     (pushnew text-style text-styles
                              :key #'device-font-postscript-name :test #'string=))))
               (when (typep record 'climi::compound-output-record)
                 (map-over-output-records #'visit record))))
      (mapc #'visit (reverse (postscript-pages stream)))
      (visit (stream-output-history stream)))
    (nreverse text-styles)))


;;; Output Protocol

(defmethod make-medium ((port postscript-port) (sheet postscript-stream))
  (make-instance 'postscript-medium :port port :sheet sheet))

(defmethod medium-miter-limit ((medium postscript-medium))
  #.(* pi (/ 11 180))) ; ?

;;; Some strange functions

(defmethod pane-viewport ((pane postscript-stream))
  nil)

(defmethod scroll-extent ((pane postscript-stream) x y)
  (declare (ignore x y))
  (values))

(defmethod change-space-requirements ((pane postscript-stream) &rest keys)
  (declare (ignore keys))
  (values))

;;; POSTSCRIPT-GRAFT

(defclass postscript-graft (graft)
  ())

(defun graft-length (length units)
  (* length (ecase units
              (:device       1)
              (:inches       (/ 72))
              (:millimeters  (/ 254 720))
              (:screen-sized (/ length)))))

(defmethod graft-width ((graft postscript-graft) &key (units :device))
  (graft-length (bounding-rectangle-width (sheet-native-region graft)) units))

(defmethod graft-height ((graft postscript-graft) &key (units :device))
  (graft-length (bounding-rectangle-height (sheet-native-region graft)) units))

(defmethod sheet-region ((sheet postscript-graft))
  (let ((units (graft-units sheet)))
    (make-rectangle* 0 0
                     (graft-width sheet :units units)
                     (graft-height sheet :units units))))

(defmethod sheet-native-region ((sheet postscript-graft))
  (paper-region (device-type (port sheet))
                (page-orientation (port sheet))))

(defun graft-units-transformation (graft)
  (ecase (graft-units graft)
    (:device +identity-transformation+)
    (:inches (make-scaling-transformation* 72 72))
    (:millimeters (make-scaling-transformation* (/ 720 254) (/ 720 254)))
    (:screen-sized (make-scaling-transformation* (graft-width graft) (graft-height graft)))))

(defun graft-orientation-transformation (graft)
  (ecase (graft-orientation graft)
    (:graphics +identity-transformation+)
    (:default (if (eql :eps (device-type (port graft)))
                  (make-reflection-transformation* 0 0 1 0)
                  (compose-transformations
                   (make-translation-transformation
                    0
                    (bounding-rectangle-height (sheet-native-region graft)))
                   (make-reflection-transformation* 0 0 1 0))))))

(defmethod sheet-native-transformation ((sheet postscript-graft))
  (compose-transformations
   (graft-orientation-transformation sheet)
   (graft-units-transformation sheet)))

;;; Port

(defmethod find-port-type ((type (eql :ps)))
  (values 'postscript-port 'identity))
