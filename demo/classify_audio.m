% CLASSIFY_AUDIO  Demo wrapper: file path in, label and confidence out.
%
% Planned interface (DECISIONS.md section 6):
%   [label, conf] = classify_audio(filepath)
%
% Loads the saved model, runs load_audio + extract_features + predict_clip,
% and prints a one-line result. Must work for any sample rate or channel
% count. It must reuse the shared functions so its result matches the batch
% pipeline exactly (Sprint 3 parity test).
%
% Sprint 3 task. TODO sprint3: implement.
