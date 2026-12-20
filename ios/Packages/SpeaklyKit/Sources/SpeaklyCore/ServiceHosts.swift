/// The two remote services the app talks to, in one place. Changing a host here
/// updates every request, Origin header and privacy text that names it. Callers
/// still require HTTPS and their own exact path allowlists.
public enum ServiceHosts {
    /// Speakly Site on ChatGPT Sites: public curriculum and the owner's private library.
    public static let site = "speakly-redesign.vigilanthibiscus32.chatgpt.site"
    /// Render gateway for the invitation-only managed beta AI (/v1/mobile/*).
    public static let managedAI = "speakly-gemini-probe-sg.onrender.com"

    public static var siteOrigin: String { "https://" + site }
    public static var managedAIOrigin: String { "https://" + managedAI }
}
