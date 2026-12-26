;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;; TrueType fonts for the characters that the standard fonts of PDF do not have.
;;; Such a font is embedded in the documents that need it.
;;;

(in-package #:clim-pdf)

(defvar *fallback-fonts* (make-hash-table :test #'equal)
  "From the name of a font file to its metrics, or to NIL when it is unusable.")

(defun standard-font-face (name)
  "The family and the face of the standard font NAME."
  (let ((bold (search "Bold" name))
        (italic (or (search "Oblique" name) (search "Italic" name))))
    (list (cond ((eql 0 (search "Courier" name)) :fix)
                ((eql 0 (search "Times" name)) :serif)
                (t :sans-serif))
          (cond ((and bold italic) '(:bold :italic))
                (bold :bold)
                (italic :italic)
                (t :roman)))))

(defun font-embeddable-p (data)
  "Does the field fsType of the table OS/2 of a font file allow to embed the font?"
  (flet ((read-bytes (position count)
           (loop with value = 0
                 for index from position below (+ position count)
                 do (setf value (+ (* 256 value) (aref data index)))
                 finally (return value))))
    (loop for entry from 12 by 16
          repeat (read-bytes 4 2)
          when (= #x4F532F32 (read-bytes entry 4))
            return (let ((type (read-bytes (+ 8 (read-bytes (+ entry 8) 4)) 2)))
                     (and (/= 2 (logand type #xF))
                          (not (logtest type #x200))))
          finally (return t))))

(defun load-fallback-font (file)
  (let ((metrics
          ;; mallet:suppress no-ignore-errors -- a font that cannot be read is not used
          (ignore-errors (pdf:load-ttf-font file))))
    (and metrics
         (font-embeddable-p (pdf::binary-data metrics))
         metrics)))

(defun fallback-font (name)
  "The metrics of a font that looks like the standard font NAME, or NIL."
  (let ((file (cdr (assoc (standard-font-face name) mcclim-truetype:*families/faces*
                          :test #'equal))))
    (when file
      (multiple-value-bind (metrics foundp) (gethash (namestring file) *fallback-fonts*)
        (if foundp
            metrics
            (setf (gethash (namestring file) *fallback-fonts*)
                  (load-fallback-font file)))))))

(defmethod clim-postscript-font:foreign-character-metrics ((medium pdf-medium) font-info char)
  (let ((font (fallback-font (clim-postscript-font:font-info-name font-info)))
        (code (char-code char)))
    (when (and font (<= (pdf::min-code font) code (pdf::max-code font)))
      (let ((metrics (aref (pdf::encoding-vector font) code)))
        (when (= code (pdf::code metrics))
          (destructuring-bind (left bottom right top)
              (map 'list (lambda (length) (* 1000 length)) (pdf::bbox metrics))
            (make-instance 'clim-postscript-font:char-metrics
                           :width (aref (pdf::pdf-widths font) code)
                           :ascent top :descent (- bottom)
                           :xmin left :xmax right)))))))

(defun draw-text-runs (string font-name)
  "Draw STRING at the text position, each run of characters in a font that has them."
  (let* ((font-info (clim-postscript-font:get-font-info
                     (clim-postscript-font:font-name-metrics-key font-name)))
         (size (clim-postscript-font:font-name-size font-name))
         (standard (pdf:get-font (%font-name-pdf-name font-name))))
    (flet ((standard-p (char)
             (and (clim-postscript-font:find-character-metrics char font-info) t)))
      (loop for start = 0 then end
            while (< start (length string))
            for kind = (standard-p (char string start))
            for end = (or (position kind string :start start :key #'standard-p :test-not #'eq)
                          (length string))
            do (pdf:set-font (if kind
                                 standard
                                 (pdf:get-font
                                  (pdf::font-name
                                   (fallback-font
                                    (clim-postscript-font:font-info-name font-info)))))
                             size)
               (pdf:draw-text (subseq string start end))))))
