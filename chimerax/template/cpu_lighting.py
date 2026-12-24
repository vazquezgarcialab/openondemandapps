# ChimeraX startup script, run by script.sh only when there is no GPU.
#
# When a structure with five or more chains is opened on its own, ChimeraX turns
# on lighting with shadows from 64 directions. In software OpenGL the first frame
# then takes most of a minute (49 s for PDB 1TUP), during which ChimeraX looks
# frozen. Switch to simple lighting right after ChimeraX applies that styling,
# before anything is drawn.
#
# It acts only where ChimeraX has just chosen the lighting: lighting the user sets
# and lighting stored in a session file are left alone.


def _install(session):
    from chimerax.atomic import Structure
    from chimerax.core.commands import run
    from chimerax.core.models import ADD_MODELS

    state = {"restoring": False}

    def models_added(_name, models):
        if state["restoring"]:
            return
        added = [m for m in models if isinstance(m, Structure)]
        # The same "is it the only model?" rule ChimeraX uses for this lighting.
        if not any(m._is_only_model() for m in added):
            return
        if session.main_view.lighting.multishadow > 0:
            run(session, "lighting simple", log=False)
            session.logger.info(
                "No GPU in this session: using simple lighting, because soft shadows "
                "are very slow to draw. To turn them on, use: lighting soft")

    session.triggers.add_handler(ADD_MODELS, models_added)
    session.triggers.add_handler(
        "begin restore session", lambda *_: state.update(restoring=True))
    session.triggers.add_handler(
        "end restore session", lambda *_: state.update(restoring=False))


_install(session)  # noqa: F821 -- ChimeraX defines `session` for scripts
