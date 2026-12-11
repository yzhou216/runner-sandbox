# SPDX-FileCopyrightText: 2026 Jingxi Deng <samueldeng78@gmail.com>
#
# SPDX-License-Identifier: AGPL-3.0-or-later

"""The skill file that ``python -m geoai skill install`` writes."""

from geoai import _skill


def test_the_description_fits_claude_ai_and_yaml():
    assert len(_skill._DESCRIPTION) <= 200
    assert ": " not in _skill._DESCRIPTION and "#" not in _skill._DESCRIPTION


def test_the_skill_file_names_the_skill_and_this_python():
    text = _skill.skill()
    assert text.startswith("---\nname: geoai\ndescription: ")
    assert _skill._DESCRIPTION in text
    assert f"{_skill.python()} -m geoai skill" in text
