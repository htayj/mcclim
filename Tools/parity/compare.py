"""Comparison of a spec argument list with an implementation's."""


def required_count(facts):
    return len(facts.get("required", []))


def most(facts):
    if facts.get("rest") and not facts.get("has_key"):
        return float("inf")
    return required_count(facts) + len(facts.get("optional", []))


def lambda_issues(spec, impl, extra_keys=(), extra_allow=False):
    """Three lists: calls the spec allows and the implementation rejects,
    spec keywords the implementation takes but does not name, and
    arguments the implementation adds."""
    breaks, unnamed, adds = [], [], []
    need, got = required_count(spec), required_count(impl)
    open_ended = impl.get("rest") and not impl.get("has_key")
    keyed = spec.get("has_key") or impl.get("has_key")
    if got > need:
        breaks.append(f"requires {got} arguments, spec {need}")
    if most(impl) < most(spec) and not (spec.get("rest") and impl.get("has_key")):
        breaks.append(f"accepts at most {most(impl)} positional arguments, spec "
                      f"{'any number' if most(spec) == float('inf') else most(spec)}")
    elif most(impl) > most(spec) and not got > need:
        if open_ended:
            named = got + len(impl.get("optional", []))
            if named < need:
                unnamed.append("arguments not named in the lambda list")
            elif not spec.get("has_key"):
                adds.append("takes &rest")
        elif spec.get("has_key"):
            breaks.append(f"takes {most(impl)} positional arguments before keywords, "
                          f"spec {most(spec)}")
        else:
            adds.append(f"takes {most(impl) - most(spec)} more optional arguments")
    if got < need <= got + len(impl.get("optional", [])):
        adds.append(f"requires only {got} of {need} arguments")
    accepted = set(impl.get("keys", [])) | set(extra_keys)
    absorbs = impl.get("allow") or extra_allow or open_ended
    if spec.get("rest") and not spec.get("has_key") and impl.get("has_key") and not absorbs:
        breaks.append("limits &rest to named keywords: " + " ".join(sorted(accepted)))
    if spec.get("allow") and not absorbs:
        breaks.append("rejects other keywords")
    missing = [key for key in spec.get("keys", []) if key not in accepted]
    if missing and absorbs:
        unnamed.append("keywords not named: " + " ".join(sorted(missing)))
    elif missing:
        breaks.append("keywords not accepted: " + " ".join(sorted(missing)))
    if keyed and not open_ended:
        extra = sorted(set(impl.get("keys", [])) - set(spec.get("keys", [])))
        if extra and not (spec.get("rest") and not spec.get("has_key")):
            adds.append("extra keywords: " + " ".join(extra))
    for ours, theirs in zip(spec.get("required", []), impl.get("required", [])):
        if isinstance(ours, dict) and isinstance(theirs, dict):
            inner = lambda_issues(ours, theirs)
            for outer, found in zip((breaks, unnamed, adds), inner):
                outer.extend("in nested list: " + issue for issue in found)
        elif isinstance(ours, dict):
            breaks.append(f"takes the form {theirs} where the spec has a list")
        elif isinstance(theirs, dict):
            breaks.append(f"destructures {ours}")
    return breaks, unnamed, adds
