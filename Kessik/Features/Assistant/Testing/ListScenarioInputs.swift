#if DEBUG && targetEnvironment(simulator) && KESSIK_HOME
enum ListScenarioInputs {
    static let mark: String = #"draft-mark 31 eyJjbGFzc19vayI6dHJ1ZSwibm90ZSI6IlVzZSB0aGUgZWFzdCBlbnRyYW5jZSBmb3IgZGVsaXZlcmllcy4iLCJ2ZXJkaWN0IjoiZ29vZCJ9"#

    static func reply(_ key: String) -> String? {
        switch key {
        case "before":
            return #"{"drafts":[{"account":"mail-a","account_name":"Fixture mail A","body":"The east entrance works for me. I will bring the revised map.","classification":"reply","created_at":"2026-12-13T09:36:00Z","id":31,"kind":"draft_reply","reason":"Synthetic example","sender":"Sam Bell","subject":"Route changes for Saturday","urgent":false},{"account":"mail-a","account_name":"Fixture mail A","body":"Trail survey","classification":"reply","created_at":"2026-12-13T09:14:00Z","event":{"end":"2026-12-18T15:00:00Z","start":"2026-12-18T14:00:00Z","title":"Trail survey"},"id":32,"kind":"propose_event","reason":"Synthetic example","sender":"Lee Park","subject":"Planning meeting for the spring trail survey and equipment inventory","urgent":true},{"account":"mail-a","account_name":"Fixture mail A","body":"The photos look good. Please use the blue cover.","classification":"reply","created_at":"2026-12-13T08:42:00Z","id":33,"kind":"draft_reply","reason":"Synthetic example","review":{"class_ok":1,"note":"","verdict":"good"},"sender":"Ari West","subject":"Print proofs","urgent":false}],"ok":true}"#
        case "saved":
            return #"{"learned":{"created_at":"2026-12-13T09:41:00Z","id":41,"sender":"Sam Bell","text":"Use the east entrance for deliveries."},"ok":true}"#
        case "unavailable":
            return #"{"error":"Synthetic list read failed.","ok":false}"#
        case "rejected":
            return #"{"error":"Synthetic review rejected.","ok":false}"#
        case "after":
            return #"{"drafts":[{"account":"mail-a","account_name":"Fixture mail A","body":"The east entrance works for me. I will bring the revised map.","classification":"reply","created_at":"2026-12-13T09:36:00Z","id":31,"kind":"draft_reply","reason":"Synthetic example","review":{"class_ok":1,"note":"Use the east entrance for deliveries.","verdict":"good"},"sender":"Sam Bell","subject":"Route changes for Saturday","urgent":false},{"account":"mail-a","account_name":"Fixture mail A","body":"Trail survey","classification":"reply","created_at":"2026-12-13T09:14:00Z","event":{"end":"2026-12-18T15:00:00Z","start":"2026-12-18T14:00:00Z","title":"Trail survey"},"id":32,"kind":"propose_event","reason":"Synthetic example","sender":"Lee Park","subject":"Planning meeting for the spring trail survey and equipment inventory","urgent":true},{"account":"mail-a","account_name":"Fixture mail A","body":"The photos look good. Please use the blue cover.","classification":"reply","created_at":"2026-12-13T08:42:00Z","id":33,"kind":"draft_reply","reason":"Synthetic example","review":{"class_ok":1,"note":"","verdict":"good"},"sender":"Ari West","subject":"Print proofs","urgent":false}],"ok":true}"#
        case "JobsFilledB":
            return #"{"jobs":[{"id":1202,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"waiting","task":"Fixture waiting job","tier":"own","updated_at":"2026-12-13T12:00:00Z"},{"id":1201,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"finished","task":"Fixture finished replacement","tier":"own","updated_at":"2026-12-13T12:00:00Z"}],"ok":true}"#
        case "ArchivedJobsFilledB":
            return #"{"jobs":[{"archived_at":"2026-12-13T13:00:00Z","id":2201,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"finished","task":"Fixture archived replacement","tier":"own","updated_at":"2026-12-13T12:00:00Z"}],"ok":true}"#
        case "DraftsFilledB":
            return #"{"drafts":[{"account":"mail-a","account_name":"Fixture mail A","body":"Synthetic draft text.","classification":"reply","created_at":"2026-12-13T12:00:00Z","event":{"end":"2026-12-14T15:30:00Z","start":"2026-12-14T15:00:00Z","title":"Fixture meeting"},"id":3203,"kind":"propose_event","reason":"Synthetic example","sender":"Sender <sender@example.invalid>","subject":"Fixture invitation","urgent":true},{"account":"mail-a","account_name":"Fixture mail A","body":"Synthetic draft text.","classification":"reply","created_at":"2026-12-13T12:00:00Z","id":3202,"kind":"draft_reply","reason":"Synthetic example","sender":"Sender <sender@example.invalid>","subject":"Fixture reply with a long subject for checking line wrapping at larger text sizes","urgent":false},{"account":"mail-a","account_name":"Fixture mail A","body":"Synthetic draft text.","classification":"reply","created_at":"2026-12-13T12:00:00Z","id":3201,"kind":"draft_reply","reason":"Synthetic example","review":{"class_ok":1,"note":"Synthetic review.","verdict":"good"},"sender":"Sender <sender@example.invalid>","subject":"Fixture reviewed reply","urgent":false}],"ok":true}"#
        case "JobsOtherAccount":
            return #"{"jobs":[{"id":1301,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"started","task":"Fixture job on account B","tier":"own","updated_at":"2026-12-13T12:00:00Z"}],"ok":true}"#
        case "ArchivedJobsOtherAccount":
            return #"{"jobs":[{"archived_at":"2026-12-13T13:00:00Z","id":2301,"model":"haiku","path":"fixtures/m1-fixture","repo":"m1-fixture","session":"","status":"finished","task":"Fixture archived job on account B","tier":"own","updated_at":"2026-12-13T12:00:00Z"}],"ok":true}"#
        case "DraftsOtherAccount":
            return #"{"drafts":[{"account":"mail-b","account_name":"Fixture mail B","body":"Synthetic draft text.","classification":"reply","created_at":"2026-12-13T12:00:00Z","id":3301,"kind":"draft_reply","reason":"Synthetic example","sender":"Sender <sender@example.invalid>","subject":"Fixture reply on account B","urgent":false}],"ok":true}"#
        default:
            return nil
        }
    }
}
#endif
