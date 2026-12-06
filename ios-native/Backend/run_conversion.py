"""Local provider entry point, launched by ColorStudioKeySetup with a Keychain key.
Never prints the key or upstream response bodies. A valid conversion consumes API credit.
"""
import argparse
import os
from pathlib import Path
from image_provider import create_outline

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('source', type=Path)
    parser.add_argument('destination', type=Path)
    parser.add_argument('--difficulty', type=int, choices=range(1, 6), default=2)
    parser.add_argument('--remove-background', action='store_true')
    parser.add_argument('--model', required=True)
    args = parser.parse_args()
    if args.destination.exists():
        parser.error('Choose a new output path; existing artwork is never overwritten.')
    try:
        data = create_outline(args.source.read_bytes(), args.difficulty, not args.remove_background, model=args.model)
        args.destination.parent.mkdir(parents=True, exist_ok=True)
        with args.destination.open('xb') as output:
            output.write(data)
        print('Converted image saved successfully.')
    except Exception:
        print('Conversion did not complete. No automatic retry was sent.')
        return 1
    finally:
        os.environ.pop('OPENAI_API_KEY', None)
    return 0
if __name__ == '__main__':
    raise SystemExit(main())
