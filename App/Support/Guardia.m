#import "Guardia.h"

NSString * _Nullable RLTentare(NS_NOESCAPE void (^blocco)(void)) {
    @try {
        blocco();
        return nil;
    } @catch (NSException *eccezione) {
        return eccezione.reason ?: eccezione.name;
    }
}
