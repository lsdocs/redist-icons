from fontawesome_free_pack import get_icon, BRANDS_GITHUB


def test_svg() -> None:
    fetched = get_icon("brands/github")
    assert fetched is not None
    assert BRANDS_GITHUB.svg == fetched.svg


def test_credit() -> None:
    """The icons' license (CC-BY-4.0) asks for credit wherever they go."""
    for slug in ("solid/star", "regular/star", "brands/github"):
        fetched = get_icon(slug)
        assert fetched is not None
        assert fetched.svg.count("<!--") == 1
        assert "Font Awesome Free" in fetched.svg
        assert "https://fontawesome.com/license/free" in fetched.svg
