(cl:in-package #:clouseau.test)

(in-suite :clouseau)

(test exports.defined
  "Every exported name has a definition."
  (is (null (loop for symbol being the external-symbols of '#:clouseau
                  unless (or (fboundp symbol)
                             (fboundp (list 'setf symbol))
                             (boundp symbol)
                             (find-class symbol nil)
                             (clim:find-command-table symbol :errorp nil)
                             (clim:find-presentation-type-class symbol nil))
                    collect symbol))))
