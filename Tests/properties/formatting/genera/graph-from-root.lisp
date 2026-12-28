(defvar *one-root* (find-symbol "FORMAT-GRAPH-FROM-ROOT" :clim))

(defun one-root-probe (stream function root &rest options)
  (apply function root
         #'(lambda (node stream) (write-string (string node) stream))
         #'(lambda (node) (cdr (assoc node '((:a :b :c) (:b :d) (:c :d)))))
         :stream stream options))

(defmacro both-roots (name &rest options)
  `(list (probe (,name :roots) (50 30)
           (one-root-probe s #'clim:format-graph-from-roots '(:a) ,@options))
         (if (and *one-root* (fboundp *one-root*))
             (probe (,name :root) (50 30)
               (one-root-probe s *one-root* :a ,@options))
             :no-such-function)))

(list
 (list :symbol *one-root*
       :external (nth-value 1 (find-symbol "FORMAT-GRAPH-FROM-ROOT" :clim))
       :arguments (and *one-root* (fboundp *one-root*) (scl:arglist *one-root*)))
 (both-roots plain)
 (both-roots vertical :orientation :vertical)
 (both-roots merged :merge-duplicates t)
 (both-roots cursor-stays :move-cursor nil)
 (both-roots cut-off :cutoff-depth 2))
