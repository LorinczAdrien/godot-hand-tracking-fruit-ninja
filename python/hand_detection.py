import json
import socket
import time
import argparse
from pathlib import Path

import cv2
import mediapipe as mp
import numpy as np


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", action="store_true", help="Show the hand tracking preview window")
    return parser.parse_args()


def run_hand_tracking_server(server_ip: str, server_port: int, preview: bool) -> None:
    """
    Run the hand tracking which sends the hand coordinates via UDP.

    Args:
        server_ip: The IP address of the server
        server_port: The port number of the server
    """
    # Setup the UDP client for sending the hand coordinates
    client_socket = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

    # Open the webcam video feed
    cap = cv2.VideoCapture(0)

    # Create a hand landmarker instance with the video mode:
    model_path = Path(__file__).parent / "hand_landmarker.task"
    options = mp.tasks.vision.HandLandmarkerOptions(
        base_options=mp.tasks.BaseOptions(model_asset_path=str(model_path)),
        running_mode=mp.tasks.vision.RunningMode.VIDEO,
        num_hands=2,
        min_hand_detection_confidence=0.5,  # default value
        min_hand_presence_confidence=0.5,   # default value
        min_tracking_confidence=0.5,        # default value
    )

    # fade in/out landmarks for video
    show_landmarks = True
    alpha = 1.0

    with mp.tasks.vision.HandLandmarker.create_from_options(options) as landmarker:
        while cap.isOpened():
            # Get a frame from the webcam
            ret, frame = cap.read()
            if not ret:
                print("Error: failed to capture image")
                break
            frame_annotated = frame.copy()
            frame_timestamp_ms = time.monotonic_ns() // 1_000_000

            # Check the frame for hands
            mp_image = mp.Image(image_format=mp.ImageFormat.SRGB, data=cv2.cvtColor(frame, cv2.COLOR_BGR2RGB))
            results = landmarker.detect_for_video(mp_image, frame_timestamp_ms)

            # One entry per hand; use top handedness (same as drawing). Higher score first.
            left_hand = None
            right_hand = None
            for hls, hds in sorted(zip(results.hand_landmarks, results.handedness),
                                   key=lambda p: p[1][0].score, reverse=True):
                lm = [[round(hl.x, 3), round(hl.y, 3), round(hl.z, 3)] for hl in hls]
                label = hds[0].category_name
                if label == "Left" and left_hand is None:
                    left_hand = lm
                elif label == "Right" and right_hand is None:
                    right_hand = lm
                if left_hand is not None and right_hand is not None:
                    break

            hand_coords = {"left": left_hand, "right": right_hand}

            # Send the hand coordinates to the client
            encoded_coords = json.dumps(hand_coords)
            # print(encoded_coords)
            client_socket.sendto(encoded_coords.encode(), (server_ip, server_port))

            # Draw the hand landmarks on the frame
            # Text is drawn after the preview is mirrored (so it stays readable): (text, bbox x, bbox right, bbox y)
            labels = []
            if results.hand_landmarks:
                for hand_landmarks, handedness in zip(results.hand_landmarks, results.handedness):
                    mp.tasks.vision.drawing_utils.draw_landmarks(
                        frame_annotated,
                        hand_landmarks,
                        mp.tasks.vision.HandLandmarksConnections.HAND_CONNECTIONS,
                        landmark_drawing_spec=mp.tasks.vision.drawing_styles.get_default_hand_landmarks_style(),
                        connection_drawing_spec=mp.tasks.vision.drawing_styles.get_default_hand_connections_style(),
                    )

                    # calculate bbox for the hand
                    pts = np.array([[int(landmark.x * frame.shape[1]), int(landmark.y * frame.shape[0])]
                                    for landmark in hand_landmarks], dtype=np.int32)
                    x, y, w, h = cv2.boundingRect(pts)

                    # scale bbox outwards by 10% from center
                    perc_inc = 0.1
                    x = int(x - w * perc_inc)
                    y = int(y - h * perc_inc)
                    w = int(w + 2 * w * perc_inc)
                    h = int(h + 2 * h * perc_inc)

                    # clamp bbox to be within the frame (clamp the edges, then recompute the size)
                    right, bottom = min(frame.shape[1], x + w), min(frame.shape[0], y + h)
                    x, y = max(0, x), max(0, y)
                    w, h = right - x, bottom - y

                    cv2.rectangle(frame_annotated, (x, y, w, h), (255, 255, 255), 2)

                    # label left/right handedness
                    classification = handedness[0].category_name
                    score = handedness[0].score
                    labels.append((f"{classification}: {score * 100:.0f}%", x, right, y))

            # Mirror the preview so it moves like a mirror; detection and the sent data use the original frame
            frame = cv2.flip(frame, 1)
            frame_annotated = cv2.flip(frame_annotated, 1)
            for text, x, right, y in labels:
                # After mirroring, the bbox's left edge is where its right edge was
                cv2.putText(
                    frame_annotated,
                    text,
                    (frame.shape[1] - right, y - 10),
                    cv2.FONT_HERSHEY_SIMPLEX,
                    0.5,
                    (255, 255, 255),
                    2,
                )

            if show_landmarks and alpha < 1.0:
                alpha += 0.05
            elif not show_landmarks and alpha > 0.0:
                alpha -= 0.05

            alpha = np.clip(alpha, 0.0, 1.0)

            frame = frame.astype(np.float32)
            frame_annotated = frame_annotated.astype(np.float32)
            frame_final = alpha * frame_annotated + (1 - alpha) * frame
            frame_final = frame_final.astype(np.uint8)

            # Send a small JPEG of the preview to Godot on the next port
            preview_small = cv2.resize(frame_final, (320 * 2, 240 * 2))
            ok, preview_jpg = cv2.imencode(".jpg", preview_small, [cv2.IMWRITE_JPEG_QUALITY, 70])
            if ok:
                client_socket.sendto(preview_jpg.tobytes(), (server_ip, server_port + 1))

            if preview:
                cv2.imshow("Hand Tracking", frame_final)
                key = cv2.waitKey(1) & 0xFF
                if key == ord("q"):
                    break
                if key == ord(" "):
                    show_landmarks = not show_landmarks

    cv2.destroyAllWindows()
    cap.release()


if __name__ == "__main__":
    run_hand_tracking_server(server_ip="127.0.0.1", server_port=4242, preview=parse_args().preview)
