# Geometry probes for Genera

`refusals` asks CLIM 72.0 on Genera 8.5 which operations on regions it has, and `findings` what
they return. Nothing runs them automatically. Each file can be evaluated alone with
`Tools/genera-oracle/oracle.sh eval`.

The answers name an error by keywords: `(:error :no-method OPERATION CLASS...)`,
`:not-rectilinear`, otherwise the type of the condition. The function `refusal` in the probe
makes them from the message, so a later run compares alike.
The answers of `refusals` were first recorded as text and rewritten by hand. A later run on Genera
gave the same.
