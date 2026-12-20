from flask import Flask, jsonify

app = Flask(__name__)

@app.route("/")
def home():
    return "AWS DevOps CI/CD Deployment Successful! Version 1.0"

@app.route("/health")
def health():
    return jsonify({"status": "healthy"}), 200

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5001)