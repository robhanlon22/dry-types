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
end
