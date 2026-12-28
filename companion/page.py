"""companion/page.py - the HTML of the page (iteration 145, #525, decision 5): one document without a script, a link or a
form, and with nothing loaded."""
import html
import re

REFRESH_SECONDS = 30
STYLE = "body { font: 15px/1.5 system-ui, sans-serif; margin: 2rem; } .error { color: #b00020; }"


def text(value):
    """A value as text for HTML and SVG: without control characters and the marks that change the writing direction, and
    escaped. Every value from the database, the configuration or an error goes through here."""
    return html.escape(re.sub(r"[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]", "", str(value)), quote=True)


def shell(body):
    """The whole document around a body that is already HTML."""
    return ('<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n'
            '<meta http-equiv="refresh" content="%d">\n<title>nightmill companion</title>\n<style>%s</style>\n</head>\n'
            '<body>\n%s\n</body>\n</html>\n' % (REFRESH_SECONDS, STYLE, body))


def document(config):
    github = config["github"]
    return shell("<h1>%s/%s</h1>" % (text(github["owner"]), text(github["repo"])))


def failure(reason):
    """The page when the configuration or the database cannot be read."""
    return shell('<h1>The page cannot be shown</h1>\n<p class="error">%s</p>' % text(reason))
