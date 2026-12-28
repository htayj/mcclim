# Layout probes for Genera

What CLIM 72.0 on Genera 8.5 does with the space of panes, with layouts and with frames. Nothing
runs them automatically. `Tools/genera-oracle/oracle.sh eval` evaluates one file.

In `frames` and `panes` an error is named by keywords, such as `(:error :no-method OPERATION
ARGUMENT...)`, `:undefined-function`, `:undefined-class` or `:too-small`, otherwise by the type of
the condition. The function `refusal` in the probe makes them from the message. The answers of
these two and of `tiny-pane` were first recorded with the text of the messages and rewritten by
hand. A later run on Genera gave the same.
