(list :typeout (get-output-stream-string *typeout*)
      :condition *mouse-condition*
      :events (reverse *mouse-events*)
      :commands (reverse *mouse-commands*)
      :activations *mouse-activations*)
