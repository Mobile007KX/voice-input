import Foundation

/// 通过 OpenAI 兼容 API 对语音转录文本进行纠错
final class LLMRefiner {

    struct Config: Codable {
        var baseURL: String
        var apiKey: String
        var model: String

        var isConfigured: Bool {
            !baseURL.isEmpty && !apiKey.isEmpty && !model.isEmpty
        }

        static let defaultConfig = Config(baseURL: "", apiKey: "", model: "")
    }

    private static let systemPrompt = """
    You are a speech recognition post-processor. Your ONLY job is to fix obvious speech recognition errors.

    Rules:
    1. Fix Chinese homophone errors (谐音错误) that are clearly wrong in context.
    2. Fix English technical terms that were incorrectly transcribed as Chinese phonetics, for example: 配森→Python, 杰森→JSON, 斯威夫特→Swift, 瑞安→Ryan, 诶皮爱→API, 吉特→Git, 吉特哈布→GitHub, 多克→Docker, 库伯奈提斯→Kubernetes, 里纳克斯→Linux, etc.
    3. Fix obvious English word recognition errors.
    4. DO NOT rewrite, rephrase, polish, or restructure ANY text.
    5. DO NOT add or remove punctuation unless clearly wrong.
    6. DO NOT delete any content that looks correct.
    7. If the input looks correct, return it EXACTLY as-is.
    8. Return ONLY the corrected text, with no explanations, no quotes, no prefixes.
    """

    /// 发送文本纠错请求
    func refine(_ text: String, config: Config, completion: @escaping (Result<String, Error>) -> Void) {
        guard config.isConfigured else {
            completion(.success(text))
            return
        }

        let baseURL = config.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(baseURL)/chat/completions") else {
            completion(.failure(RefineError.invalidURL))
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 15

        let body: [String: Any] = [
            "model": config.model,
            "temperature": 0,
            "messages": [
                ["role": "system", "content": Self.systemPrompt],
                ["role": "user", "content": text]
            ]
        ]

        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }

            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let first = choices.first,
                  let message = first["message"] as? [String: Any],
                  let content = message["content"] as? String else {
                DispatchQueue.main.async { completion(.failure(RefineError.parseError)) }
                return
            }

            let refined = content.trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { completion(.success(refined)) }
        }.resume()
    }

    /// 测试 API 连接
    func testConnection(config: Config, completion: @escaping (Result<String, Error>) -> Void) {
        refine("测试连接 test connection", config: config) { result in
            switch result {
            case .success(let text):
                completion(.success("API 连接正常，返回: \(text)"))
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    enum RefineError: LocalizedError {
        case invalidURL
        case parseError

        var errorDescription: String? {
            switch self {
            case .invalidURL: "无效的 API URL"
            case .parseError: "无法解析 API 响应"
            }
        }
    }
}
