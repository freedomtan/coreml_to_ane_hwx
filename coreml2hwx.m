#import <Foundation/Foundation.h>
#include <unistd.h>

#import "coreml_util.h"

int main(int argc, char* argv[]) {
  const char* mobilenet = "/tmp/MobileNet.mlmodel";
  const char* coreml_model_file = mobilenet;
  NSString* targetArch = @"h13";
  bool debug = false;

  int opt;
  while ((opt = getopt(argc, argv, "a:t:dh")) != -1) {
    switch (opt) {
      case 'a':
      case 't':
        targetArch = [NSString stringWithUTF8String:optarg];
        break;
      case 'd':
        debug = true;
        break;
      case 'h':
      default:
        printf("Usage: %s [-a <arch>] [-d] [path_to_mlmodel]\n", argv[0]);
        return (opt == 'h') ? 0 : 1;
    }
  }

  if (optind < argc) {
    coreml_model_file = argv[optind];
  }
  if (optind + 1 < argc) {
    debug = true;
  }

  NSURL* testURL = [NSURL fileURLWithPath:[NSString stringWithUTF8String:coreml_model_file]];
  NSLog(@"original mlmodel file: %@ ", [testURL absoluteURL]);
  NSString* baseModelName = [[[NSString stringWithUTF8String:coreml_model_file] lastPathComponent]
      stringByDeletingPathExtension];

  NSURL* compiledURL = [MLModel compileModelAtURL:testURL error:nil];
  NSString* espressonet = [[compiledURL path] stringByAppendingString:@"/model.espresso.net"];
  NSLog(@"espresso model in mlmodelc directory: %@ ", espressonet);

  int ret = mlmodelc_to_espresso_ir(espressonet);
  if (ret)
    exit(ret);

  ret = espresso_ir_hwx(baseModelName, debug, targetArch);

  return ret;
}
