# Scam Message Detector

Paste a text message to see whether it looks like a **SCAM** or **LEGITIMATE**.
This guide is for a Windows 10 or 11 laptop with a 64-bit Intel or AMD
processor. Allow **5–10 minutes** for the first setup and keep your internet
connection on while downloading. After setup, the detector works offline.
You can run it without a Codex account or Git.

## Option A. Automatic setup (recommended)

1. If you received a ZIP file, right-click it in File Explorer and select **Extract All**. Open the folder that contains `setup-windows.cmd`.
2. Double-click **setup-windows.cmd**. Keep `setup-windows.ps1` in the same folder. Windows may hide the `.cmd` ending. If you see two files named `setup-windows`, choose the one whose **Type** is **Windows Command Script**.
3. Wait for **Enter message**. The launcher finds or installs Python for your Windows account, prepares the packages, checks the model files, and starts the detector. First-time setup can take **5–10 minutes**.
4. Type `exit` when you finish. The window waits for a keypress before closing. If setup fails, it also waits so you can read the error and the next step.
5. To start the detector again, double-click the same file. It reuses the Python environment and model files that pass its checks.

## Option B. Manual setup in PowerShell

Use these steps if the launcher is blocked or you prefer to install each part yourself.

### 1. Install Python

Open the [Python 3.13 download page](https://www.python.org/downloads/release/python-31316/).
Scroll to **Files** and click **Windows installer (64-bit)**. Open the
downloaded file, tick **Add python.exe to PATH** on the first screen, then
click **Install Now**. Skip the installer if Python 3.13 (64-bit) is already
on your laptop.

### 2. Open PowerShell in the project folder

If you received the project as a ZIP file, right-click it in File Explorer
and select **Extract All**. Open the extracted folder and go to the folder
that contains `main.py` and `requirements.txt`.

Click the address bar at the top of File Explorer, type `powershell`, and
press **Enter**. In the PowerShell window that opens, copy and paste each
command below, one line at a time, and press **Enter** to run it.

### 3. Install the project's Python packages

```powershell
py -3.13 --version
py -3.13 -m venv .venv-windows
.\.venv-windows\Scripts\python.exe -m pip install -r requirements.txt
```

The first line should show `Python 3.13` followed by a patch number.
The second line creates a private Python folder for this project. It may
finish without printing anything. The last line downloads the packages.
Wait for the PowerShell prompt to return before continuing.

### 4. Download the detector files

Run these four lines in the same PowerShell window. The downloads total
about 124 MB. Skip this step if `models` already contains both files.

```powershell
New-Item -ItemType Directory -Force models
$modelUrl = "https://huggingface.co/shravan37/kavach-scam-classifier/resolve/7c0d799f65e9768e6045762a81ce78559d3e4e57"
curl.exe -fL "$modelUrl/kavach.int8.onnx" -o "models\kavach.int8.onnx"
curl.exe -fL "$modelUrl/sentencepiece.bpe.model" -o "models\sentencepiece.bpe.model"
```

In File Explorer, open `models` and check that you see
`kavach.int8.onnx` and `sentencepiece.bpe.model`.

### 5. Start the detector

```powershell
.\.venv-windows\Scripts\python.exe main.py
```

When you see **Enter message**, paste this example and press **Enter**.

> Your SBI account has been blocked. Update your KYC immediately and share your PIN to reactivate.

You should see **Prediction: SCAM**, a confidence percentage, and a bar.
To try a regular message, paste **Hi, the team meeting has moved to 2 pm**.
Type `exit` and press **Enter** to close the detector.

**To run it again**, open PowerShell from the project folder (step 2) and
repeat the launch command in step 5. Setup is only needed once per copy.

## If something goes wrong

For automatic setup, read the final message before closing the window.
After fixing the problem, double-click the launcher again to continue.

| What you see | What to do |
| --- | --- |
| `py` is not recognized or Python 3.13 is missing | Finish step 1, close PowerShell, and reopen it from the project folder. |
| Python cannot open `main.py` or find `requirements.txt` | Reopen PowerShell in the folder that contains those files (step 2). |
| `No matching distribution found for onnxruntime` | Check that `py -3.13 --version` works and that you installed the **64-bit** Python version for Intel or AMD. The pinned runtime uses a [Windows x86-64 wheel](https://pypi.org/project/onnxruntime/1.22.1/#files). |
| A package fails to import or Windows reports a missing DLL | Install the [Microsoft Visual C++ Redistributable for x64](https://aka.ms/vc14/vc_redist.x64.exe) if your administrator allows it, then try again. For missing Python packages, repeat step 3. |
| The app says local model files are missing or could not load | Check both filenames in step 4. If a download was interrupted, run step 4 again. |

## About the results

The default backend uses the [Kavach int8 ONNX model](https://huggingface.co/shravan37/kavach-scam-classifier)
on your laptop. It labels a message **SCAM** when the model's scam score
reaches 35%. The displayed confidence is the model's score for the chosen
label, so **SCAM** can appear below 50%. The score is an estimate. For an
unexpected bank message, verify it through the bank's official app.

## Optional Codex mode

If you already have the Codex CLI installed, run `codex login status` and
use `codex login` if you need to sign in to ChatGPT. In PowerShell, use:

```powershell
$env:SCAM_BACKEND = "codex"
.\.venv-windows\Scripts\python.exe main.py
```

This mode sends the message to GPT-6 Luna (`gpt-6-luna`) through
non-interactive `codex exec` and reads back a structured JSON response.
Use synthetic messages for demos in this mode. To switch back after
quitting the detector, run the following and start it again.

```powershell
$env:SCAM_BACKEND = "kavach"
.\.venv-windows\Scripts\python.exe main.py
```
