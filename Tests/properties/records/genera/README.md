# Output record probes for Genera

`findings` asks CLIM 72.0 on Genera 8.5 about output records, between `start` and `stop`. Nothing
runs it automatically.

The answers name an error by keywords: `(:error :no-method OPERATION CLASS...)`,
`:not-in-record`, `:not-an-ancestor`, otherwise the type of the condition. The function
`refusal` in the probe makes them from the message, so a later run compares alike.
The answers were first recorded with the text of the messages and rewritten by hand. A later run
on Genera gave the same.

The recorded text behind `:not-in-record` was cut off after the name of the record; the keyword is
taken from what the probe does, it deletes a record from one that does not hold it.
