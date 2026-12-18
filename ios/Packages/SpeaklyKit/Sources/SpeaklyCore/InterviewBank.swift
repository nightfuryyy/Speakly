// Derived only from v60 public interviewBank.js and matching EN labels.
// Recheck with node ios/scripts/check-interview-bank.mjs
// Required Notice: Copyright (c) 2026 QuanNDbk98
extension InterviewTrack {
    public static let bundled: [InterviewTrack] = [
        InterviewTrack(id: "general", title: "Phỏng vấn tổng quát",
                       titleEN: "General interview", questions: [
            InterviewPrompt(
                en: "Could you tell me a little about yourself?",
                vi: "Bạn có thể giới thiệu đôi chút về bản thân không?",
                tip: "Nêu công việc hoặc việc học hiện tại, một kinh nghiệm liên quan và mục tiêu tiếp theo.",
                tipEN: "Mention your current work or studies, one relevant experience and your next goal.",
                example: "I recently finished a business degree and spent six months supporting a small operations team. I enjoyed finding ways to make routine tasks easier, and I'd like to keep doing that in my next role."),
            InterviewPrompt(
                en: "What drew you to this role?",
                vi: "Điều gì khiến bạn quan tâm đến vị trí này?",
                tip: "Chọn một nhiệm vụ trong mô tả công việc và liên hệ với kinh nghiệm của mình.",
                tipEN: "Pick a task from the job description and connect it to your experience.",
                example: "I noticed this role involves improving how new customers get started. I helped rewrite our welcome emails in my last job, and I'd like to work on the whole onboarding process."),
            InterviewPrompt(
                en: "Tell me about a piece of work you're proud of.",
                vi: "Hãy kể về một việc bạn từng làm và cảm thấy tự hào.",
                tip: "Nói rõ bạn phụ trách phần nào và việc đó đã mang lại kết quả gì.",
                tipEN: "Explain what you owned and what changed because of your work.",
                example: "I built a checklist for our monthly inventory count. Two new teammates used it without needing help, and we finished the count before lunch for the first time."),
            InterviewPrompt(
                en: "Tell me about a time you received difficult feedback. How did you respond?",
                vi: "Hãy kể về một lần bạn nhận được góp ý khó nghe. Bạn đã phản ứng thế nào?",
                tip: "Nêu góp ý cụ thể, việc bạn đã thay đổi và kết quả sau đó.",
                tipEN: "Describe the feedback, what you changed and the result.",
                example: "My manager said my updates were hard to skim. I started putting the decision and deadline at the top, and teammates stopped asking me to repeat what they needed to do."),
            InterviewPrompt(
                en: "How do you decide what to do first when several tasks are urgent?",
                vi: "Khi có nhiều việc gấp, bạn quyết định làm việc nào trước bằng cách nào?",
                tip: "Giải thích cách bạn cân nhắc hạn chót, ảnh hưởng và những người đang chờ.",
                tipEN: "Explain how you weigh deadlines, impact and who is waiting.",
                example: "I check whose work is blocked and which deadlines are fixed. If two tasks still compete, I show my manager the trade-off and agree on what can move."),
            InterviewPrompt(
                en: "What would you like to ask us about the role?",
                vi: "Bạn muốn hỏi chúng tôi điều gì về vị trí này?",
                tip: "Hỏi một câu cụ thể về kỳ vọng, cách làm việc hoặc khó khăn hiện tại của nhóm.",
                tipEN: "Ask one specific question about expectations, teamwork or a current challenge.",
                example: "What would you hope the person in this role has accomplished after three months?"),
        ]),
        InterviewTrack(id: "software", title: "Kỹ sư phần mềm",
                       titleEN: "Software engineering", questions: [
            InterviewPrompt(
                en: "Walk me through a software project you worked on. What did you own?",
                vi: "Hãy giới thiệu một dự án phần mềm bạn từng tham gia. Bạn phụ trách phần nào?",
                tip: "Tóm tắt vấn đề, phần bạn trực tiếp làm và cách người dùng sử dụng tính năng.",
                tipEN: "Describe the problem, your contribution and how people use the feature.",
                example: "I worked on an appointment booking app for a clinic. I owned the confirmation flow, including sending an email with a link patients could use to reschedule."),
            InterviewPrompt(
                en: "What technical trade-off did you make on a recent project?",
                vi: "Trong một dự án gần đây, bạn đã phải cân nhắc đánh đổi gì về kỹ thuật?",
                tip: "Nêu hai phương án, ràng buộc lúc đó và lý do bạn chọn một phương án.",
                tipEN: "Explain the two options, your constraints and why you chose one.",
                example: "We kept the reporting feature in our existing app because only two teams needed it. That saved us a deployment to maintain, and we agreed to revisit the choice if usage grew."),
            InterviewPrompt(
                en: "How did you investigate a bug that was hard to reproduce?",
                vi: "Bạn đã tìm nguyên nhân của một lỗi khó tái hiện như thế nào?",
                tip: "Kể lại manh mối đầu tiên, cách bạn thu hẹp phạm vi và cách xác nhận nguyên nhân.",
                tipEN: "Share your first clue, how you narrowed the search and how you confirmed the cause.",
                example: "A date picker only failed for some users. I compared their browser settings and found they used a different date format. Switching my browser to the same format reproduced the problem."),
            InterviewPrompt(
                en: "How do you decide what to test before releasing a feature?",
                vi: "Bạn quyết định kiểm thử những gì trước khi phát hành một tính năng như thế nào?",
                tip: "Nêu luồng chính, trường hợp dễ sai và phần nào bạn sẽ kiểm thử tự động.",
                tipEN: "Name the main workflow, likely edge cases and what you would automate.",
                example: "For a booking form, I'd test a successful booking and what happens when two people pick the same slot. I'd automate both and check the full flow on a phone before release."),
            InterviewPrompt(
                en: "Tell me about a disagreement during a code review. How did you resolve it?",
                vi: "Hãy kể về một lần bất đồng khi review code. Bạn đã giải quyết thế nào?",
                tip: "Trình bày cả hai góc nhìn và căn cứ giúp hai bên đi đến quyết định.",
                tipEN: "Present both views and the evidence that helped you agree.",
                example: "A teammate wanted to extract a shared component, and I worried the two screens would evolve differently. We compared the upcoming designs and agreed to share the input while keeping the layouts separate."),
            InterviewPrompt(
                en: "What would you do if a release made an important workflow slower?",
                vi: "Bạn sẽ làm gì nếu bản phát hành khiến một thao tác quan trọng chậm đi?",
                tip: "Trình bày cách bạn đo ảnh hưởng, giảm tác động và xác nhận hệ thống đã phục hồi.",
                tipEN: "Explain how you would measure the impact, reduce it and confirm recovery.",
                example: "I'd compare response times before and after the release and check how many users were affected. If the slowdown was significant, I'd roll back the release and confirm response times had recovered."),
        ]),
        InterviewTrack(id: "product", title: "Quản lý sản phẩm",
                       titleEN: "Product management", questions: [
            InterviewPrompt(
                en: "Tell me about a product problem you helped solve. Who had the problem?",
                vi: "Hãy kể về một vấn đề sản phẩm bạn đã góp phần giải quyết. Ai gặp vấn đề đó?",
                tip: "Mô tả nhóm người dùng, tình huống họ gặp và phần bạn trực tiếp phụ trách.",
                tipEN: "Describe who was affected, what they encountered and what you did.",
                example: "New shop owners kept getting stuck when they added products. I reviewed support tickets and watched five owners try the setup. Then I worked with design to cut the number of fields they had to fill in."),
            InterviewPrompt(
                en: "How would you decide whether a feature request is worth pursuing?",
                vi: "Bạn sẽ xác định một yêu cầu tính năng có đáng triển khai không bằng cách nào?",
                tip: "Bắt đầu từ nhu cầu đằng sau yêu cầu. Nêu cách bạn kiểm tra nhu cầu và ước tính công sức.",
                tipEN: "Look for the need behind the request. Explain how you would verify it and estimate the effort.",
                example: "I'd ask what users are trying to do and how they handle it today. I'd check whether others have the same problem, then ask engineering for a rough estimate before making a decision."),
            InterviewPrompt(
                en: "How have you prioritized work when stakeholders wanted different things?",
                vi: "Bạn từng ưu tiên công việc như thế nào khi các bên liên quan muốn những thứ khác nhau?",
                tip: "Nói rõ mục tiêu chung, tiêu chí ưu tiên và cách bạn trao đổi quyết định.",
                tipEN: "State the shared goal, your priorities and how you explained the decision.",
                example: "Sales wanted a reporting export, while support wanted fewer setup errors. Our goal that quarter was to help new customers get started, so we fixed setup first and gave sales a date to revisit exports."),
            InterviewPrompt(
                en: "What would you measure after launching a new onboarding flow?",
                vi: "Bạn sẽ đo lường điều gì sau khi ra mắt quy trình hướng dẫn người dùng mới?",
                tip: "Chọn chỉ số gắn với giá trị người dùng nhận được và một dấu hiệu cần theo dõi thêm.",
                tipEN: "Choose a metric that reflects user value and a second signal to watch.",
                example: "I'd track how many new accounts complete their first real task within a week. I'd also look at setup-related support tickets to see whether customers are running into new problems."),
            InterviewPrompt(
                en: "Tell me about a time customer feedback changed your plan.",
                vi: "Hãy kể về một lần phản hồi của khách hàng khiến bạn thay đổi kế hoạch.",
                tip: "Kể giả định ban đầu, điều bạn nghe được và quyết định cụ thể sau đó.",
                tipEN: "Describe your assumption, what customers said and the decision you made.",
                example: "We planned to add more dashboard filters. In interviews, customers said they only opened the dashboard to check one weekly number. We tested putting that number on the home screen and delayed the filter work."),
            InterviewPrompt(
                en: "What would you do if usage was far below expectations after launch?",
                vi: "Bạn sẽ làm gì nếu sau khi ra mắt, mức sử dụng thấp hơn nhiều so với kỳ vọng?",
                tip: "Kiểm tra số liệu trước, rồi tìm bước người dùng bỏ dở hoặc lý do họ chưa dùng.",
                tipEN: "Check the data first. Then look for where users drop off or why they never start.",
                example: "I'd verify the tracking and see where people drop out. Then I'd talk to a few people who saw the feature but skipped it, so we could decide whether to improve how they find it or revisit the feature itself."),
        ]),
        InterviewTrack(id: "sales", title: "Kinh doanh và bán hàng",
                       titleEN: "Business development and sales", questions: [
            InterviewPrompt(
                en: "What kind of customers have you worked with, and what did you help them achieve?",
                vi: "Bạn từng làm việc với nhóm khách hàng nào và giúp họ đạt được điều gì?",
                tip: "Nêu nhóm khách hàng, nhu cầu thường gặp và một kết quả cụ thể.",
                tipEN: "Describe the customers, their common needs and a concrete result.",
                example: "I worked with owners of small fitness studios. I helped them move class bookings online so staff could spend less time answering scheduling calls."),
            InterviewPrompt(
                en: "How do you prepare for a first call with a new prospect?",
                vi: "Bạn chuẩn bị thế nào cho cuộc gọi đầu tiên với khách hàng tiềm năng?",
                tip: "Nêu thông tin bạn tìm trước và một câu hỏi mở bạn sẽ dùng trong cuộc gọi.",
                tipEN: "Mention what you research before the call and an open question you would ask.",
                example: "I look at the company's website and check how customers currently book with them. On the call, I ask them to walk me through a busy day so I can understand where they lose time."),
            InterviewPrompt(
                en: "How do you decide whether a sales opportunity is worth pursuing?",
                vi: "Bạn quyết định có nên tiếp tục theo đuổi một cơ hội bán hàng như thế nào?",
                tip: "Giải thích cách bạn xác nhận nhu cầu, thời điểm và người có quyền quyết định.",
                tipEN: "Explain how you check the need, timing and who makes the decision.",
                example: "I ask what needs to change, who will make the decision, and when they want something in place. If the problem matters but the timing is unclear, I agree on a date to check back."),
            InterviewPrompt(
                en: "How would you respond if a prospect said your price was too high?",
                vi: "Bạn sẽ trả lời thế nào nếu khách hàng tiềm năng cho rằng giá quá cao?",
                tip: "Hỏi họ đang so sánh với điều gì, rồi liên hệ giá với nhu cầu và ngân sách của họ.",
                tipEN: "Ask what they are comparing the price to. Then relate the price to their needs and budget.",
                example: "I'd ask whether the price is above their budget or higher than another quote. Then I'd review what they need this quarter and see whether a smaller package would cover it."),
            InterviewPrompt(
                en: "Tell me about a deal you lost. What did you learn?",
                vi: "Hãy kể về một thương vụ bạn đã để mất. Bạn học được điều gì?",
                tip: "Nêu lý do bạn xác nhận được và một thay đổi cụ thể trong cách bán hàng sau đó.",
                tipEN: "Give a reason you verified and a specific change you made to your sales approach.",
                example: "The office manager liked our demo, but finance had already picked a vendor. I learned to ask who else is involved and how far along the decision is before I spend time preparing a proposal."),
            InterviewPrompt(
                en: "How would you manage your pipeline if you were behind target halfway through the quarter?",
                vi: "Bạn sẽ quản lý các cơ hội bán hàng thế nào nếu đến giữa quý vẫn chưa theo kịp chỉ tiêu?",
                tip: "Nêu cách rà soát cơ hội hiện có, chốt bước tiếp theo và tìm thêm khách hàng.",
                tipEN: "Explain how you would review open deals, agree on next steps and find new customers.",
                example: "I'd review which deals have a clear next step and could close this quarter. I'd focus on moving those forward, set aside time each day for outreach, and tell my manager early if the forecast still looked light."),
        ]),
    ]
}
