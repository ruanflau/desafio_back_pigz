<?php

namespace App\EventListener;

use Symfony\Component\EventDispatcher\Attribute\AsEventListener;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Event\ExceptionEvent;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;
use Symfony\Component\HttpKernel\KernelEvents;
use Symfony\Component\Validator\Exception\ValidationFailedException;

/**
 * Toda resposta de erro em /api sai em JSON, no mesmo formato do JWT:
 * {"code": 404, "message": "..."} e, nos erros de validação, "errors": {"campo": "mensagem"}.
 */
#[AsEventListener(event: KernelEvents::EXCEPTION)]
final class ApiExceptionListener
{
    private const MESSAGES = [
        Response::HTTP_FORBIDDEN => 'Acesso negado.',
        Response::HTTP_NOT_FOUND => 'Recurso não encontrado.',
        Response::HTTP_METHOD_NOT_ALLOWED => 'Método não permitido.',
        Response::HTTP_UNPROCESSABLE_ENTITY => 'Dados inválidos.',
    ];

    public function __invoke(ExceptionEvent $event): void
    {
        if (!str_starts_with($event->getRequest()->getPathInfo(), '/api')) {
            return;
        }

        $exception = $event->getThrowable();

        if (!$exception instanceof HttpExceptionInterface) {
            // Erro inesperado: sem detalhes internos na resposta
            $event->setResponse($this->json(
                ['code' => 500, 'message' => 'Erro interno no servidor.'],
                Response::HTTP_INTERNAL_SERVER_ERROR,
            ));

            return;
        }

        $status = $exception->getStatusCode();
        $data = ['code' => $status, 'message' => $this->message($exception, $status)];

        // Erros de validação do #[MapRequestPayload]: lista campo => mensagem
        $previous = $exception->getPrevious();
        if ($previous instanceof ValidationFailedException) {
            $data['message'] = self::MESSAGES[Response::HTTP_UNPROCESSABLE_ENTITY];
            foreach ($previous->getViolations() as $violation) {
                $data['errors'][$violation->getPropertyPath()] = $violation->getMessage();
            }
        }

        $event->setResponse($this->json($data, $status, $exception->getHeaders()));
    }

    /**
     * @param array<string, mixed>  $data
     * @param array<string, string> $headers
     */
    private function json(array $data, int $status, array $headers = []): JsonResponse
    {
        $response = new JsonResponse($data, $status, $headers);
        $response->setEncodingOptions(JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);

        return $response;
    }

    /** Mensagens dos nossos controllers passam; as genéricas do Symfony são traduzidas */
    private function message(HttpExceptionInterface $exception, int $status): string
    {
        $message = $exception->getMessage();
        $generic = '' === $message
            || str_starts_with($message, 'Access Denied')
            || str_contains($message, 'object not found')
            || str_starts_with($message, 'No route found');

        return $generic ? (self::MESSAGES[$status] ?? Response::$statusTexts[$status] ?? 'Erro.') : $message;
    }
}
