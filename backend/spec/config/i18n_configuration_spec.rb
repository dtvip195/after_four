require "rails_helper"

RSpec.describe "I18n platform configuration" do
  it "restricts locale selection to English and Vietnamese" do
    expect(I18n.available_locales).to contain_exactly(:en, :vi)
    expect(I18n.default_locale).to eq(:en)
    expect(I18n.enforce_available_locales).to be(true)
  end

  it "loads Vietnamese Rails translations" do
    expect(I18n.t("errors.messages.accepted", locale: :vi)).to eq("phải được đồng ý")
  end

  it "falls back from missing Vietnamese copy to deliberate English copy" do
    expect(I18n.t("hello", locale: :vi)).to eq("Hello world")
  end

  it "returns the standard missing marker when neither supported locale has copy" do
    expect(I18n.t("after_four.deliberately_absent", locale: :vi))
      .to eq("Translation missing: vi.after_four.deliberately_absent")
  end

  it "rejects locales outside the allowlist" do
    expect { I18n.with_locale(:ja) { I18n.t("hello") } }
      .to raise_error(I18n::InvalidLocale)
  end
end
