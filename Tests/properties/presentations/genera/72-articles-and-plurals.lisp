(defun probe-default-describe (description &rest counts)
  (mapcar #'(lambda (count)
              (handler-case
                  (with-output-to-string (stream)
                    (default-describe-presentation-type description stream count))
                (error (condition) (list :signals (type-of condition)))))
          (or counts '(1 nil t 2))))
(mapcar #'(lambda (word) (list word (probe-default-describe word)))
        '("" "x" "u" "city" "day" "box" "ox" "vax" "class" "church" "buzz" "path" "wife" "leaf"
          "woman" "human" "child" "Box" "BOX" "CITY" "small box" "box of chalk"
          "8 items" "11th item" "3 items" "one item" "once" "apple" "Egg" "eunuch" "unicorn"
          "uninformed" "uniform" "unix" "umbrella" "user" "hour" "fff" "xl400" "x400" "http server" "yes"
          "sheep" "*" "-x" probe-symbol))
