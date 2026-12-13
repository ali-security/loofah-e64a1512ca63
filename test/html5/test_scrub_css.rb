# frozen_string_literal: true

require "helper"

class UnitHTML5Scrub < Loofah::TestCase
  include Loofah

  describe "hex values" do
    it "handles upper case" do
      assert_equal "background:#ABC012;", Loofah::HTML5::Scrub.scrub_css("background: #ABC012")
    end
    it "handles lower case" do
      assert_equal "background:#abc012;", Loofah::HTML5::Scrub.scrub_css("background: #abc012")
    end
  end

  describe "css functions" do
    it "allows safe functions" do
      assert_equal(
        "background-color:linear-gradient(transparent 50%, #ffff66 50%);",
        Loofah::HTML5::Scrub.scrub_css("background-color: linear-gradient(transparent 50%, #ffff66 50%);"),
      )
    end

    it "disallows unsafe functions" do
      assert_equal(
        "",
        Loofah::HTML5::Scrub.scrub_css("background-color: haxxor-fun(transparent 50%, #ffff66 50%);"),
      )
    end

    # see #199 for the bug we're testing here
    it "allows safe functions in shorthand css properties" do
      assert_equal(
        "background:linear-gradient(transparent 50%, #ffff66 50%);",
        Loofah::HTML5::Scrub.scrub_css("background: linear-gradient(transparent 50%, #ffff66 50%);"),
      )
    end
  end

  describe "property string values" do
    it "allows hypenated values" do
      text = "font-family:'AvenirNext-Regular';"

      assert_equal(text, Loofah::HTML5::Scrub.scrub_css(text))

      text = 'font-family:"AvenirNext-Regular";'

      assert_equal(text, Loofah::HTML5::Scrub.scrub_css(text))
    end

    it "allows embedded spaces in values" do
      text = "font-family:'Avenir Next';"

      assert_equal(text, Loofah::HTML5::Scrub.scrub_css(text))

      text = 'font-family:"Avenir Next";'

      assert_equal(text, Loofah::HTML5::Scrub.scrub_css(text))
    end

    it "does not allow values with embedded or irregular quotes" do
      assert_empty(Loofah::HTML5::Scrub.scrub_css(%q(font-family:'AvenirNext"-Regular';)))
      assert_empty(Loofah::HTML5::Scrub.scrub_css(%q(font-family:"AvenirNext'-Regular";)))

      assert_empty(Loofah::HTML5::Scrub.scrub_css("font-family:'AvenirNext-Regular;"))
      assert_empty(Loofah::HTML5::Scrub.scrub_css(%q(font-family:'AvenirNext-Regular";)))

      assert_empty(Loofah::HTML5::Scrub.scrub_css('font-family:"AvenirNext-Regular;'))
      assert_empty(Loofah::HTML5::Scrub.scrub_css(%q(font-family:"AvenirNext-Regular';)))
    end

    it "keeps whitespace around delimiters if it's already there" do
      assert_equal(
        "font:13px / 1.5 Arial , sans-serif;",
        Loofah::HTML5::Scrub.scrub_css("font: 13px / 1.5 Arial , sans-serif;"),
      )
    end

    it "does not insert spaces around delimiters if they aren't already there" do
      assert_equal(
        "font:13px/1.5 Arial, sans-serif;",
        Loofah::HTML5::Scrub.scrub_css("font: 13px/1.5 Arial, sans-serif;"),
      )
    end
  end

  describe "whitespace" do
    it "converts all whitespace to a single space except initial and final whitespace" do
      assert_equal("font:12px Arial;", Loofah::HTML5::Scrub.scrub_css("font: \n\t 12px \n\t Arial \n\t ;"))
    end
  end

  describe "colors" do
    it "allows basic and extended colors" do
      text = "background-color:blue;"

      assert_equal(text, Loofah::HTML5::Scrub.scrub_css(text))

      text = "background-color:brown;"

      assert_equal(text, Loofah::HTML5::Scrub.scrub_css(text))

      text = "background-color:lightblue;"

      assert_equal(text, Loofah::HTML5::Scrub.scrub_css(text))
    end

    it "does not allow non-colors" do
      text = "background-color:blurple;"

      assert_empty(Loofah::HTML5::Scrub.scrub_css(text))
    end
  end

  describe ".prefixed_attribute_name" do
    it "qualifies a namespaced attribute with its prefix" do
      node = Loofah.html4_fragment(%(<svg><use xlink:href="#p"></use></svg>)).at_css("use")

      assert_equal(["xlink:href"], node.attribute_nodes.map { |a| Loofah::HTML5::Scrub.prefixed_attribute_name(a) })
    end

    it "uses the bare name when there is no namespace" do
      node = Loofah.html4_fragment(%(<a href="#p"></a>)).at_css("a")

      assert_equal(["href"], node.attribute_nodes.map { |a| Loofah::HTML5::Scrub.prefixed_attribute_name(a) })
    end
  end

  describe ".scrub_attribute_value" do
    it "reports that a removed uri attribute needs no further scrubbing" do
      node = Loofah.html4_fragment(%(<a href="javascript:alert(1)"></a>)).at_css("a")

      assert(Loofah::HTML5::Scrub.scrub_attribute_value(node, node.attribute_nodes.first))
      assert_empty(node.attribute_nodes)
    end

    it "reports that a permitted uri attribute still needs scrubbing" do
      node = Loofah.html4_fragment(%(<a href="http://example.com/"></a>)).at_css("a")

      refute(Loofah::HTML5::Scrub.scrub_attribute_value(node, node.attribute_nodes.first))
      assert_equal("http://example.com/", node["href"])
    end

    it "removes an svg href that is not a local reference" do
      node = Loofah.html4_fragment(%(<svg><use href="http://bad.com/x"></use></svg>)).at_css("use")

      refute(Loofah::HTML5::Scrub.scrub_attribute_value(node, node.attribute_nodes.first))
      assert_empty(node.attribute_nodes)
    end

    it "keeps an svg href that is a local reference" do
      node = Loofah.html4_fragment(%(<svg><use href="#p"></use></svg>)).at_css("use")

      refute(Loofah::HTML5::Scrub.scrub_attribute_value(node, node.attribute_nodes.first))
      assert_equal("#p", node["href"])
    end
  end

  describe ".scrub_attributes" do
    it "keeps scrubbing the remaining attributes after removing one" do
      fragment = Loofah.html4_fragment(%(<svg><use href="http://bad.com/x" fill="url(http://bad.com/) #fff"></use></svg>))

      assert_equal(%(<svg><use fill="#fff"></use></svg>), fragment.scrub!(:strip).to_s)
    end

    it "keeps scrubbing the remaining attributes after a uri attribute is removed" do
      fragment = Loofah.html4_fragment(%(<svg><use href="javascript:alert(1)" fill="url(http://bad.com/) #fff"></use></svg>))

      assert_equal(%(<svg><use fill="#fff"></use></svg>), fragment.scrub!(:strip).to_s)
    end
  end
end
