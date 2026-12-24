extends RefCounted
## 市場摘要與交盤回執的英文要說清楚：看不出付了多少、報酬還沒入帳、資料盤留在委託方。
static func run(s: TestSuite) -> void:
	var language := Story.language
	Story.language = "en"
	var body := StoryItems.find(&"ch1_market_summary").body_text().to_lower()
	s.check(body.contains("doesn't show how much has been paid"), "M17 English warns that the page cannot establish payment")
	var receipt := StoryItems.find(&"ch1_delivery_receipt").body_text().to_lower()
	s.check(receipt.contains("tomorrow morning") and receipt.contains("not yet paid"), "the English handoff receipt says the pay is checked tomorrow and not yet paid")
	s.check(receipt.contains("stays with the client"), "the English handoff receipt does not grant ownership of the original disk")
	Story.language = language
