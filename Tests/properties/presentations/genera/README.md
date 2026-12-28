# Presentation probes for Genera

What CLIM 72.0 on Genera 8.5 does with presentation types and contexts. Nothing runs them
automatically. `Tools/genera-oracle/oracle.sh eval` evaluates one file.

In `16-command-contexts` an error is named by keywords, `(:signals :no-method OPERATION
ARGUMENT...)`, otherwise by the type of the condition. The function `refusal` in the probe makes
them from the message. These answers were first recorded with the text of the messages and
rewritten by hand. A later run on Genera, after `00-setup`, `10-translators` and `15-contexts`,
gave the same. The string in the answers of `75-types-of-objects` is what `present-to-string`
returns for a vector, and no message; the probe writes `address` in place of the number in it.
