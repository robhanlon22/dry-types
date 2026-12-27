# frozen_string_literal: true

RSpec.describe Dry::Types::Composition do
  let(:t) { Dry.Types }

  %i[& > |].each do |operator|
    context "with #{operator}" do
      let(:type) { t::Integer.public_send(operator, t::Integer) }

      it "returns the outer constraint failure even if the operands accept the input" do
        positive = type.constrained(gt: 0)
        result = positive.try(-1)

        expect(result).to be_failure
        expect(result.input).to eql(-1)
        expect(result.error).to be_a(Dry::Types::ConstraintError)
        expect(result.error.message).to include("gt?(0, -1)")
        expect(positive.try(-1) { :failed }).to be(:failed)
      end

      it "does not apply constructors again to an evaluated default" do
        increment = t::Integer.constructor { |value| value + 1 }
        default = increment.public_send(operator, increment).default(1)

        expect(default.try.input).to eql(default.call)
      end
    end
  end

  it "checks the operands before applying a constraint to an intersection" do
    positive = (t::Params::Integer & t::String).constrained(gt: 0)

    expect(positive["2"]).to eql(2)
    expect(positive.try("2").input).to eql(2)
    expect(positive.valid?("2")).to be(true)
    expect(positive.try("oops")).to be_failure
    expect(positive.try("-1").input).to eql(-1)
  end

  it "checks the coerced result of a matching implication" do
    positive = (t::String > t::Params::Integer).constrained(gt: 0)

    expect(positive["2"]).to eql(2)
    expect(positive.try("-1")).to be_failure
    expect(positive.call("-1") { |value| value }).to eql(-1)
  end

  it "keeps an implication that also accepts nil when constraining a sum" do
    type = ((t::String > t::Params::Integer) | t::Symbol).constrained(included_in: [2, :ok])

    expect(type["2"]).to eql(2)
    expect(type[:ok]).to be(:ok)
    expect(type[nil]).to be_nil
    expect(type.try("3")).to be_failure
  end

  it "keeps the intersection when nil is the right branch" do
    type = ((t::String & t::String) | t::Nil).constrained(min_size: 2)

    expect(type["ab"]).to eql("ab")
    expect(type.valid?("a")).to be(false)
    expect(type[nil]).to be_nil
  end

  it "retains an explicit nil coercion when constraining an optional intersection" do
    type = (t::Params::Nil | (t::Params::Integer & t::String)).constrained(gt: 0)

    expect(type[""]).to be_nil
    expect(type["1"]).to eql(1)
    expect(type.try("-1")).to be_failure
  end

  it "builds rules for constrained operands without a standalone rule" do
    schema = t::Nominal::Hash.schema(id: t::Integer)
    map = t.Map(t::Symbol, t::Integer)
    required = (schema & map).rule
    conditional = (schema > map).rule

    expect(required.(id: 1)).to be_success
    expect(required.(other: 2)).to be_failure
    expect(conditional.(other: "ignored")).to be_success
    expect(conditional.(id: 1, other: "invalid")).to be_failure
  end

  it "checks array members when evaluating an intersection rule" do
    rule = (t.Array(t::Integer) & t::Array).rule

    expect(rule.([1])).to be_success
    expect(rule.(["invalid"])).to be_failure
  end

  it "runs the operand's constructor before its rule" do
    positive = t::Params::Integer.constrained(gt: 0)
    rule = (t::String & positive).rule

    expect(rule.("1")).to be_success
    expect(rule.("-1")).to be_failure
    expect(rule.("invalid")).to be_failure
  end

  describe "representing nested types" do
    it "distinguishes implication trees that accept different inputs" do
      left = (t::Integer > t::String) > t::Date
      right = t::Integer > (t::String > t::Date)

      expect(left.valid?(:other)).to be(false)
      expect(right.valid?(:other)).to be(true)
      expect(left.name).to eql("(Integer > String) > Date")
      expect(right.name).to eql("Integer > (String > Date)")
      expect(left.inspect).not_to eql(right.inspect)
    end

    it "shows the grouping of mixed operators in type names" do
      expect(((t::Integer | t::String) & t::Date).name).to eql("(Integer | String) & Date")
      expect((t::Integer | (t::String & t::Date)).name).to eql("Integer | (String & Date)")
      expect((t::Integer | t::String | t::Date).name).to eql("Integer | String | Date")
    end

    it "retains grouping through constructors and constraints" do
      branch = (t::Integer | t::String).constructor(&:itself).constrained(included_in: [1, "2"])

      expect((branch & t::Date).name).to eql("(Integer | String) & Date")
    end

    it "retains metadata on a nested composition of the same kind" do
      inner = (t::Nominal::String & t::Nominal::Integer).meta(label: :inner)
      outer = inner & t::Nominal::Date

      expect(outer.inspect).to include("Intersection<Nominal<String> & Nominal<Integer> meta={label: :inner}>")
    end

    it "prints a composition subclass without recursing back into inspect" do
      subclass = Class.new(Dry::Types::Intersection)
      type = subclass.new(t::Nominal::Integer, t::Nominal::String)

      expect(type.inspect).to eql("#<Dry::Types[Intersection<Nominal<Integer> & Nominal<String>>]>")
    end
  end
end
